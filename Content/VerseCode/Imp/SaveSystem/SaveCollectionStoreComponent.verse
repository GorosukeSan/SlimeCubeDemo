using { /Verse.org/SceneGraph }
using { /Verse.org/Simulation }
using { Library.CollectionSystem }

# What it does: keeps the unlocked collection entries in the player's save data (save_data.CollectionIds), so they survive between sessions.
#   The Library's collection_component asks this component; the save data itself stays in this game (SaveData.verse)
# Placement: the same entity as collection_component
# Notes: every access goes through the save functions, which check Player.IsActive[] (a player who left has nothing read or written)
save_collection_store_component<public> := class<final_super>(collection_store_component):

    IsUnlocked<override>(Agent:agent, Id:string)<decides><transacts>:void =
        Player := player[Agent]
        Player.HasCollectionId[Id]

    Unlock<override>(Agent:agent, Id:string):logic =
        if (Player := player[Agent]) then Player.AddCollectionId(Id) else false
