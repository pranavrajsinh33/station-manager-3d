# Station Manager 3D

Open project.godot in Godot 4.5 or later Standard and run the project. The loading scene requests the station scene asynchronously. The main scene builds the station and loads local audio. No network connection is required during play.

## First shift

1. Start at Ahmedabad (ADI), the only playable station. The yellow sign opens the eight-line operating board. Use Camera to inspect a platform, Select for its current train, or Route to reserve a free track. Destinations identify train services. The layout and schedule are fictional.
2. Select L101 and tap P1. The train waits outside the station on red. Choose another compatible platform to change the reservation before clearance.
3. Tap Entry to turn the signal green. Entry returns to red at the platform. After boarding, tap Exit to close the doors and authorize departure. The line stays occupied until the last car clears.
4. For a through service, reserve a compatible free line and clear Exit first. Clear Entry to let the train pass without stopping.
5. The shift runs from 05:00 until midnight in eight minutes at 1×. The report shows on-time, late and unfinished trains, completed through movements, peak traffic and a service record. Stopping trains are scored when departure starts, through trains when their centre reaches the station midpoint. Late seconds use simulation time.

Drag to pan, pinch to zoom, twist to orbit and slide two fingers vertically to tilt. On desktop use left drag, right drag and wheel. Hold Up or Down on the camera panel, R/F or Page Up/Page Down to fly vertically. Shift speeds up keyboard movement. Adjusting height releases train follow and allows tilting up to the sky. Panning keeps your height. Reset restores the station overview. Continue restores a saved free view, while a saved train-follow view opens in overview. Menus pause the shift when opened. In Timetable, tap Run 1× to operate the station live. Pause freezes the clock again. Back keeps the speed you selected, or restores the previous speed if you never changed it. The camera follows the same frame as the train. Simulation uses 100 ms ticks and presentation samples the remaining frame fraction. Medium and High target 60 FPS. Low and battery saver cap rendering at 30 FPS.

## Operations

The optional first-shift guide marks the next control with › for L101, EX12 and the first non-stop service. Platform suggestions are optional. The guide follows the selected train after a reassignment or a saved shift resumes. Switch it off on the welcome screen or in Settings. The welcome screen also offers Low, Medium and High graphics presets.

Wheel impacts follow each moving train's distance along the rails. A double beep sounds when Exit is cleared for a stopping train, before the doors close. Both use the SFX volume slider.

The queue, Lines and Timetable let you reserve platforms and clear signals. Leave the signal red to hold a train. Day one has 18 services. The second train arrives after 34 seconds. Later shifts add up to five services, with at least 18 seconds between arrivals.

### Approach switches

Each service arrives on an available outer track before you reserve a platform. On a fresh shift L101 comes to outer signal 2. Select P3 directly, or select P2 and change to P3 while Entry is red. The desk shows **Outer 2 → P3**. Clear Entry to turn signal 2 green and send the train across the highlighted switches to platform 3. The outer track and platform reservation are saved independently. Use the Approach camera for an overview or CAM to follow the locomotive. Each vehicle follows the same crossover at its own distance along the rails. If two paths overlap, the second Entry stays red until the first train clears the junction. Parallel routes can proceed together.

Stopping services have a 19-second approach allowance. Through trains run at a constant 23 metres per simulation second along the route. The north portal, outer signal and junction geometry are defined in RailLayout.

### Passenger movement and signs

Each platform has a double-sided service board under its central canopy. The board shows the assigned service and destination, warns of non-stop trains and counts down boarding. The ring on the dispatch desk shows seconds remaining until Exit becomes available. A finished countdown leaves the train waiting for manual clearance.

Passengers gather beside the doors during approach, leave space for passengers getting off and board in staggered groups. They are visual only. The train clock drives their movement and restores their positions on resume. Seven [rigged Indian passenger models](Models/Passengers/CREDITS.md) use reusable pools with 12, 24 or 36 visible passengers on Low, Medium or High. The procedural walk cycle places alternate feet along each path and raises them over the door sill. Crowd animation updates at up to 30 Hz, independently of the train renderer. Nearby visible passengers raise the crowd ambience.

See [rolling stock credits](Models/Rail/CREDITS.md) and [signal and road vehicle credits](Models/Traffic/CREDITS.md).

## Saves

Rain is optional in Settings and changes drops, outdoor surface reflections and the ambient mix without changing train timing.

The game stores shifts and settings in `user://dispatch.json` with a previous version at `user://dispatch.json.bak`. The earlier career file `user://railway.json` is left untouched. Continue restores platform reservations and signal states. Settings → Restart this shift returns to the opening checkpoint.

## Assets and integration

- Data/stations.json defines Ahmedabad and its eight platforms. RailLayout maps platform numbers to world coordinates. Metres, Y up and Z along the tracks. Platform centres are at X ±9.1 m and rail centres at X ±2.4 m. The timetable row format is elapsed seconds, identifier, fleet key, destination and mandatory through lane (0 for stops). TimetableManager merges additional peak and through services for new shifts.
- Models/Rail contains the CC0 GLBs. Use a centred mesh, +X forward, +Y up and linear vertex colours in COLOR_0. IndianTrain fits each car to its assigned span. Shaders/RailPaint.gdshader handles Compatibility colour conversion.
- Audio/manifest.json defines stereo music and ambience, mono rolling loops and one-shots. AudioManager creates Music, SFX and Ambience buses routed to Master. The three optional PA speech files change.wav, express.wav and delay.wav go under Audio/SFX. Missing clips are skipped. The packaged music, ambience and effects were created with Sound and converted to Ogg Vorbis or mono PCM.
- [Station texture credits](Textures/CREDITS.md)
- [Materials, static lighting and Android export](ANDROID.md)

### Ahmedabad platform hall

Cycle the camera to **Hall** with the camera preset button or V to see the station building on Platform 1. Tapping the building uses the same selection and reservation controls as tapping Platform 1. All eight platforms have Gujarati, Hindi and English station boards, tactile safety strips and colour-banded edges. The hall is a fictional addition to Ahmedabad. See [station model and font credits](Models/Station/CREDITS.md).

### Evening lighting and river view

Use the camera preset button or V to cycle to **River** after Panorama. This view looks west across a fictional riverfront beyond the station. The boats, hills and river are scenery. The dispatch clock controls the sun, cloud lighting and reflections. Evening light is strongest around 18:00–19:00.

The station uses procedural surface finishes, instanced leaf cards and ridged terrain. The new materials need no external image files. Existing textured model skins and baked indirect lighting remain in use. The volumetric pass approximates shade from the eight shelters and footbridge. Soft bloom is enabled on Medium and High with Battery Saver off. Colour grading, vignette and grain are confined to the 3D view.
