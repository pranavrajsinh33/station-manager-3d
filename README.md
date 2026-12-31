# Station Manager 3D

Open project.godot in Godot 4.5 or later Standard and run the project. The loading scene requests the station scene asynchronously. The main scene builds the station and loads local audio. No network connection is required during play.

## Tutorial

Choose **Tutorial** on the welcome screen. New players must finish all seven chapters before Start Operations becomes available. Existing saved careers can continue directly. The optional first-day guide provides separate reminders during normal operations.

Follow the gold outline to use the highlighted control. Reading steps wait for Continue. Live demonstrations advance the practice timetable to the next decision and pause automatically. The lesson covers the dispatch desk, cameras, rerouting, manual and automatic signaling, conflicts, overtaking, freight loops, departure alerts, results and settings.

An offline AI narrator reads the tutorial in English. Mute silences the voice without hiding the text or muting station sounds. Replay starts the current explanation again. You can act before the voice finishes. Live demonstrations wait for both the train movement and narration to finish. The Master slider controls overall volume.

Training uses its own five-service timetable. Finish Tutorial saves the unlock and returns to the main menu. Closing the game partway through leaves training incomplete. Reopening Tutorial starts the exercise from the beginning. Training does not replace your live dispatch, camera position or scores.

## Continuous operations

1. Start at Ahmedabad (ADI), the only playable station. The yellow sign opens the eight-line operating board. Use Camera to inspect a platform, Select for its current train, or Route to reserve a free track. Destinations identify train services. The layout and schedule are fictional.
2. Select L101 and tap P1. The train waits outside the station on red. Choose another compatible platform to change the reservation before clearance.
3. Tap Entry to turn the signal green. Entry returns to red after the tail clears the junction. After boarding, tap Exit to close the doors and authorize departure. The line stays occupied until the last car clears.
4. On the main desk, tap any available compatible platform for a **NON-STOP** passenger service. Both signals clear automatically once both ends are safe. The train passes through the selected platform without boarding. Freight keeps manual Exit then Entry controls.
5. The clock starts at 05:00. A full day takes 60 minutes at 1× or 30 minutes at 2×. Midnight advances the date without interrupting a train, releasing a route or opening a report. Log shows cumulative punctuality and completed passes.

### Interlocking

The Interlocking button opens the live track diagram. North is on the left and south is on the right. Even numbers are inbound outer tracks, odd numbers are departure tracks. All eight central platforms work in both directions. A platform number is independent of its approach and departure tracks.

1. Tap the service at an occupied end, then an available platform. Tap another platform to reroute before clearance. Tap an Exit line button at the opposite end to set the outbound points, or keep the suggested exit.
2. Cyan shows the selected planned route, green shows locked routes, and amber bars show train occupancy. Signal dots report the actual aspects. The interlocking locks all intervening lines on that end. Two disjoint paths can run together. An overlapping movement must wait until the last coach clears.
3. Tap the signal dots or the Entry and Exit buttons. For a stop, use Entry and then Exit after boarding. For any through train assigned from Interlocking, clear Exit first to lock both paths, then Entry. Tap a green Exit again to return it to red before the train starts its departure or receives through clearance. Cancel releases a reservation or armed through route only while the train is behind its red entry signal.
4. Tap 3D to follow the selected service. Back returns to dispatch. The diagram opens at the current simulation speed. Pause is available on the diagram.

### Train priority and departure alerts

The colored number beside a train ID gives its priority. Platform numbers use P. Lower ranks go first among actionable services and among automatic routes waiting for the same switches. Equal ranks use the earliest deadline, then arrival order. A higher priority cannot override a red signal, a hold or an occupied route.

| Rank | Color | Services |
| --- | --- | --- |
| #1 | Gold | Vande Bharat and Rajdhani |
| #2 | Orange | Tejas Express and Tejas VIP |
| #3 | Violet | Gatimaan |
| #4 | Blue | Superfast, Shatabdi and Humsafar sleeper |
| #5 | Turquoise | MEMU |
| #6 | Gray | Freight |

In Interlocking, a bell sounds when a train can depart. The ready strip lists platforms and train IDs. Tap it to select a train, or tap again to cycle through several ready trains. Clear Exit to dispatch the selected train. A held or blocked service joins the strip when released and clear. The bell follows the SFX volume setting.

### First overtake

On a new game, select **L101** at **Outer P2** on the north side and reserve P1. Tap **Hold** and clear **Entry**. The local will board and stay at P1. About 21 simulation seconds after the start, **VB22** approaches from the same end. In Interlocking, select it and tap P4. Keep **Exit line 3** on the south side, then tap Exit and Entry. On the main desk, just tap P4 for automatic clearance. Wait until the Vande Bharat has passed the local and the pass count increases. Tap P1, **Release**, then **Exit**. Releasing a hold never turns a signal green automatically.

To stop an otherwise non-stop freight, reserve a platform of at least 144 m and tap **Loop** before arming its exit. It stops without boarding. Release and clear Exit after the faster service passes. A queued train waiting outside the station does not earn a pass.

Drag to pan, pinch to zoom, twist to orbit and slide two fingers vertically to tilt. On desktop use left drag, right drag and wheel. Hold Up or Down on the camera panel, R/F or Page Up/Page Down to fly vertically. Shift speeds up keyboard movement. Adjusting height releases train follow and allows tilting up to the sky. Panning keeps your height. Reset restores the station overview. Continue restores a saved free view, while a saved train-follow view opens in overview. Menus other than Interlocking pause operations when opened. In Timetable, tap Run 1× to operate the station live. Pause freezes the clock again. Back keeps the speed you selected, or restores the previous speed if you never changed it. The camera follows the same frame as the train. Simulation uses 100 ms ticks and presentation samples the remaining frame fraction. Medium and High target 60 FPS. Low and battery saver cap rendering at 30 FPS.

## Dispatch controls

The optional first-day guide marks the next control with › for L101, EX12 and the first non-stop service. Platform suggestions are optional. The guide follows the selected train after a reassignment or a saved game resumes. Switch it off on the welcome screen or in Settings. The welcome screen also offers Low, Medium and High graphics presets.

Wheel impacts follow each moving train's distance along the rails. A double beep sounds when Exit is cleared for a stopping train, before the doors close. Both use the SFX volume slider.

The queue, Lines and Timetable let you reserve platforms and clear signals. Leave the signal red to hold a train. The timetable shows the next 16 services. The mix changes between early service, morning rush, midday, evening peak, late service and night freight. When the station backs up, new arrivals wait upstream and their times move together to avoid a burst of trains.

### Approach switches

Each service arrives on an available outer track before you reserve a platform. On a new game L101 comes to outer signal 2. Select P3 directly, or select P2 and change to P3 while Entry is red. The desk shows **Outer at Platform 2 → P3**. Clear Entry to turn signal 2 green and send the train across the highlighted switches to platform 3. The outer track and platform reservation are saved independently. Use the Approach or South camera for an overview or CAM to follow the locomotive. Each vehicle follows the same crossover at its own distance along the rails. If two paths overlap, the second Entry stays red until the first train clears the junction. Parallel routes can proceed together.

Stopping services have a 33-second approach allowance. Through trains accelerate to 23 metres per simulation second along the route. The mirrored portals, outer signals and junction geometry are defined in RailLayout.

### Passenger movement and signs

Each platform has a double-sided service board under its central canopy. The board shows the assigned service and destination, warns of non-stop trains and counts down boarding. The ring on the dispatch desk shows seconds remaining until Exit becomes available. A finished countdown leaves the train waiting for manual clearance.

Passengers gather beside the doors during approach, leave space for passengers getting off and board in staggered groups. They are visual only. The train clock drives their movement and restores their positions on resume. Seven [rigged Indian passenger models](Models/Passengers/CREDITS.md) use reusable pools with 12, 24 or 36 visible passengers on Low, Medium or High. The procedural walk cycle places alternate feet along each path and raises them over the door sill. Crowd animation updates at up to 30 Hz, independently of the train renderer. Nearby visible passengers raise the crowd ambience.

See [rolling stock credits](Models/Rail/CREDITS.md) and [signal and road vehicle credits](Models/Traffic/CREDITS.md).

## Saves

Rain is optional in Settings and changes drops, outdoor surface reflections and the ambient mix without changing train timing.

The game stores ongoing operations and settings in `user://dispatch.json` with a previous version at `user://dispatch.json.bak`. The earlier career file `user://railway.json` is left untouched. Continue restores the clock, approaching trains, platform reservations, signals, holds, exit choices and upcoming services. Legacy saves retain their station time and active trains and receive a new rolling timetable.

## Assets and integration

- Data/stations.json defines Ahmedabad and its eight platforms. RailLayout maps platform numbers to world coordinates. Metres, Y up and Z along the tracks. Platform centres are at X ±9.1 m and rail centres at X ±2.4 m. The timetable row format is elapsed seconds, identifier, fleet key, destination and suggested through lane (0 for stops). TimetableManager appends travel direction (+1 north to south, -1 south to north) when generating live calls.
- Models/Rail contains the CC0 GLBs. Use a centred mesh, +X forward, +Y up and linear vertex colours in COLOR_0. IndianTrain fits each car to its assigned span. Shaders/RailPaint.gdshader handles Compatibility colour conversion.
- Audio/manifest.json defines stereo music and ambience, mono rolling loops and one-shots. AudioManager creates Music, SFX and Ambience buses routed to Master. The three optional PA speech files change.wav, express.wav and delay.wav go under Audio/SFX. Missing clips are skipped. The packaged music, ambience and effects were created with Sound and converted to Ogg Vorbis or mono PCM.
- [Station texture credits](Textures/CREDITS.md)
- [Materials, static lighting and Android export](ANDROID.md)

### Ahmedabad platform hall

Cycle the camera to **Hall** with the camera preset button or V to see the station building on Platform 1. Tapping the building uses the same selection and reservation controls as tapping Platform 1. All eight platforms have Gujarati, Hindi and English station boards, tactile safety strips and colour-banded edges. The hall is a fictional addition to Ahmedabad. See [station model and font credits](Models/Station/CREDITS.md).

### Evening lighting and river view

Use the camera preset button or V to cycle to **River** after Panorama. This view looks west across a fictional riverfront beyond the station. The boats, hills and river are scenery. The dispatch clock controls the sun, cloud lighting and reflections. Evening light is strongest around 18:00–19:00.

The station uses procedural surface finishes, instanced leaf cards and ridged terrain. The new materials need no external image files. Existing textured model skins and baked indirect lighting remain in use. The volumetric pass approximates shade from the eight shelters and footbridge. Soft bloom is enabled on Medium and High with Battery Saver off. Colour grading, vignette and grain are confined to the 3D view.
