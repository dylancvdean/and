# Optional terrain

On a playable 8×8 pack, add top-level `<elevation at="57" feet="10"/>` elements
to set individual hex heights (0–60 feet; omitted hexes are flat). Add
`<edge from="56" to="57" kind="climb"/>` for a climbable edge. Endpoints must
be adjacent and at different heights. Edges are bidirectional: `stairs` are
safe at normal movement cost, `climb` costs extra, and `ledge` blocks uphill
walking. Unmarked rises over 5 feet also block uphill walking; an uncontrolled
drop deals 1d6 per 10 feet. Keep a walkable route to required landmarks and exits.

# XML content packs v1

[Harbor of Moths](../content/harbor.xml) is an original playable court with a lamp. Walk to tile 18 and use Light. The lamp stays lit through save, travel and reload. Dim reverses it. Inspect leaves state untouched.

## Authoring

A UTF-8 document has one `pack` root. All text goes in quoted XML attributes. Keep the file within 256 KiB. IDs are ASCII identifiers up to 48 characters long. Tile IDs start at zero in the upper left, with each row following the last.

```xml
<pack version="1" name="Small quay" width="4" height="4" spawn="12" intro="A bell rings.">
  <class id="bell">
    <property id="rung" value="no"/>
    <interaction id="ring" property="rung" requires="no" set="yes" text="The pilot waves."/>
  </class>
  <room id="pier" x="0" y="0" width="4" height="4"/>
  <entity id="pier_bell" class="bell" at="6" role="signal"/>
</pack>
```

The small example shows the general engine schema. The current Lantern Reach adventure needs an 8×8 grid, spawn tile 56, at most twelve walls and three entities with roles `keeper`, `gate` and `relic`. Additional entities can use their own unique roles. Avoid role names `name` and `rocks`, which identify scene fields. Use interaction IDs distinct from built-in adventure commands.

* **Rooms and walls.** Rectangular rooms partition the whole grid without overlap. The maximum grid is 64×64. Each `wall` has one blocked `at` tile. Put walls along shared boundaries except for explicit doorways.
* **Doors and links.** A `door` names its `id`, `room` and walkable `at` tile. A `link` pairs two door IDs using `from` and `to`. Each pair permits movement in both directions across two adjacent tiles in different rooms. Every door must be paired exactly once. These links operate inside one scene. Region travel uses [world crossings](world.md).
* **Assets.** An `asset` maps an `id` to an existing normalized `res://` path in `src`. Supported references are PNG, SVG, WebP, WAV and Ogg. Keep project resources installed on each client. The loader never executes pack code. Import or package the XML and associated assets when exporting Godot projects.
* **Classes.** At most 128 definitions can be loaded. A `class` has an `id`, optional `asset` ID and optional `extends` ID. Subclasses can replace the asset, properties or interactions of a parent. Parents may appear later. Unresolved parents and cycles fail validation.
* **Properties and actions.** Declare string properties by `id` and `value`. An `interaction` needs an `id` and public `text`. Optionally specify all three of `property`, `requires` and `set` to gate and change one property atomically. Interactions cannot adjust arbitrary campaign fields. An `entity` references a class and supplies `id`, `role` and `at`. It can override the asset and initial declared property values.
* **Validation.** Walls, entities and doors cannot overlap. The spawn must be walkable and free of entities. All doors and entities must be reachable by cardinal steps. XML parse errors, unknown elements and invalid references reject the whole pack.

## Host API

Preload `res://engine/content.gd`. Call `Content.load_pack(path)` on the host or `Content.parse(bytes)` for in-memory XML. An empty dictionary means rejection. The compiled dictionary contains the intro, grid, scene, class definitions, resolved entities with mutable property values, asset references and geometry. Store the compiled dictionary with the campaign. Check `Content.valid(pack)` after loading.

Call `Content.actions(pack, at)` on a validated pack to enumerate action IDs. Run `Content.interact(candidate_pack, at, id)` against a private candidate copy using the authoritative position. A rejected action returns an empty string. On success, include the returned public text in the journal and commit the validated candidate.

Run `godot --headless --script tests/content.gd` to check the sample and malformed variants.
