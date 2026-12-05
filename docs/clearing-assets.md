# Clearing assets

The pines, boulders, grass and flowers come from Kenney's **Nature Kit 2.1**,
released under CC0 1.0. Seven original GLBs are vendored unchanged in
`app/art/nature`. They have self-contained materials. The clearing assigns
a shared local palette at runtime. The hillside, trail and mountain geometry
are built within QuestOS. [Nature Kit](https://kenney.nl/assets/nature-kit) ·
[CC0 license](https://creativecommons.org/publicdomain/zero/1.0/) ·
[Archived distribution and license](https://github.com/leaukojo/carlito/tree/55ccad782ca8af0d4e58a115a00a03ece879cee9/kit/raw/nature).

| Object | Low | High |
| --- | --- | --- |
| Near pines | `tree_pineTallA`, 78 triangles | Kit's matching `tree_pineTallA_detailed`, 134 triangles |
| Boulders | `rock_largeA`, 80 triangles | `rock_largeA_smooth`, 30,720 triangles |

The smooth boulder is a bundled derivative made in Blender 4.3.2 by welding
coincident vertices, applying four Catmull-Clark subdivisions, restoring the
original local bounding box and smoothing normals. Both boulders use the
same two material slots. Automatic mesh LOD generation is disabled so the
selected detail remains explicit. The distant `tree_pineDefaultA`,
`grass_large`, `flower_purpleA` and `flower_yellowA` stay fixed. All assets
ship in the APK. Blender is only an authoring tool for the derivative.
