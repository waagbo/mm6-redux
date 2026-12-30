# Light by the game's hours, rendered with a Godot sun

Outdoors, the light changes with the hour of the clock. MM6.exe decides when dawn and dusk fall,
how dark the night gets and which sky and arch picture show. A Godot sun renders that light: it
moves across the sky, casts shadows, and changes colour through the day. Everywhere else the
viewer copies what the game does. Here it does not copy the game's look, a flat dimming of
the whole world, because the high resolution ground, buildings and creature models are lit by
Godot's sun, and only a moving sun gives them a dawn, a dusk and shadows. The timings and how
dark it gets stay the game's, so scripts, opening hours and the player's sense of when night
falls still match the game. A Shift key, like the viewer's other switches, holds the world at
daylight for checks and screenshots that need to see it.

The sun is also drawn in the sky, where the light comes from. The game shades walls and ground by
where its sun is, but shows none, though its files hold a picture of one. Here the shadows and the
glints on the sea point at one spot in the sky, which looked wrong while it was empty.

## Considered options

- **Exactly the game's look.** Dim the world's light and swap the sky picture, with no moving
  sun. Faithful, but the HD models and ground would look flat at every hour.
- **A modern day/night cycle.** A full Godot sky with sun, moon and stars, following the game's
  hours only loosely. It looks good, but night would no longer fall when the game says it does.

## Stars and sunsets

The game shows neither: at night it draws the day's clouds dark, though its files hold a
picture of the stars and one of a sunset. The viewer does the same from the start, and has them
behind a Shift key of their own. The stars come out and go in as the game's night does, with an
hour of sunset between them and the day. The key changes the sky and the haze that meets it at
the horizon, not the light on the ground.
