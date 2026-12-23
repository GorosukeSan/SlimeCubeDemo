using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { /Verse.org/SpatialMath }
using { /Verse.org/Assets }
using { Library.SceneGraphSystem }
using { Library.PlayerSystem }
using { Library.CharacterSystem }
using { Library.CharacterSystem.MoveKit }
using { Library.PickupSystem }
using { Library.CollectionSystem }
using { CoreSystem }
using { CourseSystem }
using { VerseAsset.Audio }
using { VerseAsset.Sound }
using { FlowSystem.TooltipKit }

# What it does: the sounds of the custom character. Plays the cue that fits what just happened to this body:
#   Jump / AirJump / Dash / Land (the body's actions), Bounce (launched by a bounce pad; core_bounced_event), Pickup (an item's effect started),
#   Respawn (sent back to a checkpoint), Grab / Release (rope swing), Bump (bounced off another player), Clear (touched the crystal),
#   Mission (a mission achieved), Unlock (a new collection entry), Tag (this player became IT in the tag mode).
#   A cue without a sound is simply silent, so sounds can be added one at a time
# Placement: the custom character's entity. Nothing else to place: each cue's sound is made on first use as a child entity with the project's
#   one-shot sound preset (VerseAsset/Audio MSS_PlayRandom_Oneshot_Preset) holding that cue's sound_wave (VerseAsset/Sound S_<Cue>, made by the sound files in VerseAsset/Sound)
# From outside: PlayCue(name)
# Notes: sounds play in the world at the body, so nearby players hear them too
flow_sound_component<public> := class<final_super>(component):

    # Loudness of every cue (1 = as recorded). Default 1
    @editable:
        ToolTip := SoundVolumeToolTip
        Categories := array{FlowSoundCategory}
    Volume<public>:float = 1.0
    # Each play is pitched up or down at random by up to this much (0 = always the same). Default 0.04
    @editable:
        ToolTip := SoundPitchSpreadToolTip
        Categories := array{FlowSoundCategory}
    PitchSpread<public>:float = 0.04

    var<private> Motor:?character_motor_component = false
    # The sound made for each cue so far
    var<private> Players:[string]sound_component = map{}
    var<private> Waves:[string]sound_wave = map{}
    var<private> Subscriptions:[]cancelable = array{}

    OnBeginSimulation<override>():void =
        (super:)OnBeginSimulation()
        if (Found := Entity.GetComponent[character_motor_component]):
            set Motor = option{Found}
            set Subscriptions += array{Found.ActionEvent.Subscribe(OnAction)}
        if (Runner := Entity.GetComponent[flow_runner_component]):
            set Subscriptions += array{Runner.RespawnedEvent.Subscribe(OnRespawned)}
        if (Swing := Entity.GetComponent[character_swing_component]):
            set Subscriptions += array{Swing.SwingingChangedEvent.Subscribe(OnSwinging)}
        if (Bump := Entity.GetComponent[core_player_bump_component]):
            set Subscriptions += array{Bump.BumpedEvent.Subscribe(OnBumped)}

    # Things owned by the game root are looked up a moment later (they may start after this body)
    OnSimulate<override>()<suspends>:void =
        Sleep(0.5)
        if (Game := Entity.FindFlowGame[]):
            set Subscriptions += array{Game.ClearedEvent.Subscribe(OnCleared)}
            if (Missions := Game.Entity.GetComponent[flow_mission_component]):
                set Subscriptions += array{Missions.AchievedEvent.Subscribe(OnMission)}
            if (Tag := Game.Entity.GetComponent[flow_tag_mode_component]):
                set Subscriptions += array{Tag.TaggedEvent.Subscribe(OnTagged)}
        if (Collection := Entity.FindScopedComponent[collection_component]):
            set Subscriptions += array{Collection.UnlockedEvent.Subscribe(OnUnlocked)}

    OnEndSimulation<override>():void =
        for (Each : Subscriptions):
            Each.Cancel()
        set Subscriptions = array{}
        set Motor = false
        set Players = map{}
        (super:)OnEndSimulation()

    # Plays the sound named Cue (silent if this character has no such sound)
    PlayCue<public>(Cue:string):void =
        if (Ready := Players[Cue]):
            Ready.Play()
        else if (Wave := FindWave[Cue]):
            Holder := entity{}
            Entity.AddEntities(array{Holder})
            Made := MSS_PlayRandom_Oneshot_Preset{Entity := Holder}
            set Made.Sounds = array{Wave}
            set Made.VolumeBase = Volume
            set Made.VolumeRandomSpread = 0.0
            set Made.PitchBase = 1.0
            set Made.PitchRandomSpread = PitchSpread
            Holder.AddComponents(array{Made})
            if (set Players[Cue] = Made) {}
            Made.Play()

    # The sound of a cue. Fails for a cue without one (the table is made on first use)
    FindWave<private>(Cue:string)<decides><transacts>:sound_wave =
        if (Waves.Length = 0):
            set Waves = map{
                "Jump" => S_Jump_asset, "AirJump" => S_AirJump_asset, "Land" => S_Land_asset, "Dash" => S_Dash_asset, "Pickup" => S_Pickup_asset,
                "Respawn" => S_Respawn_asset, "Bounce" => S_Bounce_asset, "Bump" => S_Bump_asset, "Grab" => S_Grab_asset, "Release" => S_Release_asset,
                "Clear" => S_Clear_asset, "Mission" => S_Mission_asset, "Tag" => S_Tag_asset, "Unlock" => S_Unlock_asset}
        Waves[Cue]

    IsMine<private>(Agent:agent)<decides><transacts>:void =
        Found := Motor?
        Found.FindOwner[] = Agent

    OnReceive<override>(SceneEvent:scene_event):logic =
        if (Notice := pickup_effect_owner_event[SceneEvent], Notice.Notice = pickup_effect_notice.Started, IsMine[Notice.Agent], Notice.Picked.FindSource[]):
            PlayCue("Pickup")
        else if (core_bounced_event[SceneEvent]):
            PlayCue("Bounce")
        false

    OnAction<private>(Action:character_action):void =
        case (Action):
            character_action.Jumped => PlayCue("Jump")
            character_action.WallKicked => PlayCue("Jump")
            character_action.AirJumped => PlayCue("AirJump")
            character_action.Dashed => PlayCue("Dash")
            character_action.Landed => PlayCue("Land")
            _ => {}

    OnRespawned<private>(Position:vector3):void =
        PlayCue("Respawn")

    OnSwinging<private>(Swinging:logic):void =
        PlayCue(if (Swinging?) then "Grab" else "Release")

    OnBumped<private>(Other:character_motor_component):void =
        PlayCue("Bump")

    OnCleared<private>(Payload:tuple(agent, course_map_component, float)):void =
        if (IsMine[Payload(0)]):
            PlayCue("Clear")

    OnTagged<private>(NewIt:?agent):void =
        if (Agent := NewIt?, IsMine[Agent]):
            PlayCue("Tag")

    OnMission<private>(Payload:tuple(agent, course_map_component, course_mission)):void =
        if (IsMine[Payload(0)]):
            PlayCue("Mission")

    OnUnlocked<private>(Payload:tuple(agent, collection_entry_component)):void =
        if (IsMine[Payload(0)]):
            PlayCue("Unlock")
