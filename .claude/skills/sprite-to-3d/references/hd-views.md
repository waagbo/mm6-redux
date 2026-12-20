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
   `check` lays each redrawn outline over the sprite's and prints the overlap per view. So far
   every sheet has scored 0.97–0.99; below 0.9 the script says so, and the sheet is not used.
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
