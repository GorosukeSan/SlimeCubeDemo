# Makes the folders under VerseAsset (modules UEFN generates from the uassets) public. From Imp, use them like using { VerseAsset.Mesh }
Material<public> := module {}
Mesh<public> := module {}
Texture<public> := module {}
UI<public> := module {}

# Sounds: the wave assets (S_*, made by VerseAI tools) and the sound presets that play them
Sound<public> := module {}
Audio<public> := module {}
