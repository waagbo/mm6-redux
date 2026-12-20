# High-resolution reference views

The sprite's views from `ref_views.py` are enlargements of a figure about 100 pixels tall, so
Meshy gets blur to work from and makes a soft model (the old Goblin's scimitar was a blurry pink
plane). The standard route since 2026-12-20, which the owner called "a huge improvement", is to
have an image model redraw all four views at once as one 4K turnaround sheet, using the
sprite's views only as a layout guide, and to build the model from that sheet.

The method comes from the HD intro remake. Asked to redo or widen a single picture, the image
model sometimes stretches it (a planet came out 12% too tall). It keeps places, sizes and
proportions when it gets the old picture unstretched on a canvas the shape of the output, and
is told to use it for layout only and to draw every pixel new. One sheet keeps the four views
the same character.

## Cost

ElevenLabs bills `gemini-nano-banana-3` at 4K, 1:1, with one input picture at **859 credits a
sheet**; an edit with two input pictures costs 1,031. ElevenLabs is a separate account from
Meshy. Run the node with `estimate_only` first; when it answers `needs_confirmation`, tell the
owner the cost and wait for a yes. The Meshy model from the four views costs 30 credits as
before.

## Steps

1. **Layout guide.** Take the four sprite views from step 2 and lay them out unstretched, 1024 px
   each, in a 2x2 grid on a 2048 px grey canvas (front, front34 / side, back):
   ```bash
   .venv/bin/python <skill>/scripts/hd_views.py canvas <scratch>/<name>_views <name> <scratch>/<name>_canvas.png
   ```
2. **Upload it to an ElevenLabs flow.** `creative_create_flow` (one flow can hold all the creatures
   of a batch), `creative_create_asset_upload` with the canvas's exact byte size, a curl PUT with
   `Content-Type: image/png`, then `creative_finalize_asset_upload` with the flow id. That returns
   the canvas's node id.
3. **The generation node.** `creative_add_flow_node` with model `gemini-nano-banana-3`, the
   canvas node connected as its image input, and `model_parameters`
   `{"aspect_ratio": "1:1", "resolution": "4K", "background": "transparent", "thinking_level": "high"}`.
   The prompt follows the template below. Estimate, ask, then `creative_run_flow_nodes`, and
   poll `creative_get_flow_run_status` until it completes.
4. **Download** the 4096 px sheet from its `download_url` into a new, empty scratch folder.
5. **Cut and check:**
   ```bash
   .venv/bin/python <skill>/scripts/hd_views.py split <sheet.png> <name> <scratch>/<name>_hd_views
   .venv/bin/python <skill>/scripts/hd_views.py check <scratch>/<name>_views <name> <sheet.png>
   ```
   `split` refuses a sheet with no transparency: the background has to come out transparent.
   `check` lays each redrawn outline over the sprite's and prints the overlap per view, with
   each outline's height/width. A solid figure scores 0.95–0.99. Thin parts score lower
   without anything being wrong, because the redrawn lines are sharper and thinner than the
   sprite's blur: the Spider's legs gave 0.92–0.94, the dock ship's rigging 0.89–0.91. Below
   0.9 the script prints `LOOK`. Then compare the height/width pairs: the ship's matched to
   0.01 in every view, and side by side its hull, masts and yards sat where the sprite's do, so
   its sheet was used. A pair that differs, or a part that moved, means the sheet is not used.
6. **Colours, by eye.** `check` cannot see colour. Put the sheet beside the canvas and compare
   every garment, the hair, the skin and every carried thing:
   ```bash
   .venv/bin/python <skill>/scripts/hd_views.py compare <scratch>/<name>_canvas.png <sheet.png> <scratch>/<name>_compare.jpg
   ```
   The Goblin's first sheet gave his blackened iron armour a light steel finish. An edit fixed
   it: a second node on the same flow with the sheet and the canvas as inputs, "Image 1 is the
   sheet, image 2 the layout guide: make the armour dark blackened iron as in image 2, change
   nothing else" (1,031 credits). Its outline score stayed 0.98.
7. Back to SKILL.md step 3 with the four `<scratch>/<name>_hd_views/<name>_<view>.png` (front
   first), each about 1–2 MB. Keep the sheet: step 3 saves it as
   `assets/models_hd/refs/<name>_sheet.png` (Git LFS). The canvas and the sprite views are
   the game's own pixels and are never committed.

## The prompt

Write it for this one character. Say it is a layout guide, ask for a redraw, describe exactly
what the sprite shows, and repeat the layout rules. The Apprentice Mage's prompt, as run:

> Image 1 is a layout guide: four low-resolution renders of the same character from a 1998
> fantasy role-playing game, arranged in a 2x2 grid on flat grey. Top left: front view. Top
> right: three-quarter front view. Bottom left: side view (profile). Bottom right: back view.
>
> Redraw the whole image anew as a high-resolution character turnaround sheet of this one
> character, in the style of a high-end stylised 3D CGI character model from a modern AAA
> fantasy game: physically based materials, fine detail in skin, hair, cloth, leather and
> wood, natural colours true to the original, natural human skin tones.
>
> The character (keep exactly what he is and wears): an apprentice mage, a sturdy bearded man
> with shoulder-length dark brown hair and a full dark beard; a short red woollen shoulder cape
> over his shoulders and upper chest; a sleeveless brown leather jerkin moulded over a muscular
> chest; a rope belt with two small red cloth pouches hanging at the front; a short brown
> leather kilt; red hose on the legs; black knee-high leather boots; black leather wrist cuffs.
> In his right hand a tall plain wooden staff with a knobbed top, standing upright beside him
> from the ground to above his head; the left hand is empty, hanging at his side.
>
> Use the guide for layout only: each figure keeps the pose, proportions, height, width,
> stance and position of its quadrant exactly as in the guide, the staff in the same hand at
> the same place, nothing stretched or squashed. Draw every pixel new: none of the guide's
> blurry low-resolution pixels may remain. All four views show the identical character with
> the same design and colours.
>
> Even neutral studio lighting, no cast shadows, no floor, transparent background. Full body
> visible in each view, nothing cropped, nothing overlapping between the views. No text, no
> labels, no grid lines.

Notes from the four New Sorpigal creatures:

- Name every garment with its colour and material, and say which hand holds what. Whatever
  you leave out, the model reinvents.
- Say "natural human skin tones" for people: without it, skin drifted cold and bluish in the
  intro remake.
- For a monster, describe the colour of metal and leather as dark or light in plain words
  ("dark blackened iron"). "Armour" alone came out as polished steel.
- One character per sheet. A sheet stays a sheet of the sprite's pose; the T-pose model for
  rigging is made from the same four views (see `rigging.md`).

## Scenery (the dock ship and the barrel, 2026-12-20)

The same route works for a decoration, with the prompt's character paragraph describing the
object (the ship: "a small late-medieval three-masted sailing ship, a caravel: ... the off-white
canvas sails furled and bunched up along the yards; tan hemp rigging ...").

- **Four views** (the dock ship `shp` has five directions): as a creature, `ref_views.py` and
  `hd_views.py canvas`, then `multi_image_to_3d` from the four cut views.
- **One view** (`bigbarel`, most props): there is nothing for `canvas` to lay out. Enlarge the
  one picture (Lanczos) to about 1600 px tall and centre it on a 2048 px grey canvas. The
  barrel's prompt: "Image 1 is a layout guide: a low-resolution picture of a wooden barrel ...
  Redraw it anew as one high-resolution picture of this same barrel, in the style of a
  high-end 3D prop from a modern AAA fantasy game ...", then the barrel described (staves,
  four riveted iron hoops and where each sits), and the usual layout rules ("keep the
  barrel's shape, bulge, proportions, height, width, angle of view and position exactly as in
  the guide"). Do not `split` the result: crop the object out of the 4K sheet with about 12%
  margin and give that one picture to `image_to_3d`.
- The redraw can leave a faint haze around the object, alpha below about 64, that reaches the
  sheet's edges, so a crop by "everything not fully transparent" takes the whole sheet. Set
  alpha below 64 to 0 before finding the object's box.
- Meshy's front for a model from four views is not always +Z: the ship came out lying along
  x with the bow at -X. Render from yaw 0, -90, 180 and 90 (`blender_frames.py`) beside the old
  model, then `scripts/turn_y.py <in> <out> <degrees>` turns it about the up axis (90 brings a
  front at -X round to +Z) without mirroring it.
