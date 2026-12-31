# Android delivery

## Build environment

- Install the same Godot Standard export templates as the editor version. Configure OpenJDK 17 and the Android SDK in Editor Settings → Export → Android. Use the platform and build tools required by that template.
- Install the Android build template from the Project menu. Run `python3 Native/install.py` from this directory after each template installation. It merges the manifest overlay and installs the Java immersive window bridge into android/build.
- Use the Android preset with Gradle, a minimum SDK of 28, ARMv7 and ARM64, sensor landscape, immersive mode and the Compatibility renderer. Native/Sound is excluded from game resources. Keep the converted Audio assets and JSON manifest in the export.
- Create build/ and export a debug APK for sideloading. For distribution enable package signing on the bundle preset, use a unique package ID, increasing version code, release signing key held outside the project, Android App Bundle format and an .aab output path. Disable debug export for release. Keep credentials outside version control.

## Material workflow

Seven [Poly Haven texture sets](Textures/CREDITS.md) ship as 1K JPEG maps. The shader accepts PNG overrides in the same folders and falls back to tinted surfaces when a set is incomplete. Set normal and ORM imports to linear data and use mipmaps for all three maps.

| File | Import |
| --- | --- |
| base.jpg | Albedo in sRGB |
| normal.jpg | Tangent-space normal, OpenGL Y orientation |
| orm.jpg | Linear occlusion in red, roughness in green, metallic in blue |

Use repeating UVs with mipmaps. World-space projection repeats over one metre or two metres on paving. Use 512–1024 px for props and 1024–2048 px for large surfaces. Choose VRAM Compressed and ETC2 for baseline hardware. Use ASTC only on compatible hardware. Avoid duplicating textures for every station.

## Android packaging

1. Import the project in the desktop editor, install the matching Android build template and apply the manifest overlay with `python3 Native/install.py`. Reapply it after a template refresh.
2. Use the Android preset for a debug APK. The Android Bundle preset uses the same landscape, ARM and API 28 configuration with AAB output.
3. The bundle preset defaults to an unsigned release. To produce a signed bundle, enable Package → Signed and set the production package ID, version code, version name and release signing credentials locally. Keep the signing key and credentials outside the repository.
4. From the project root, use the appropriate export command.

```sh
mkdir -p build
godot --headless --export-debug "Android" build/Station.apk
godot --headless --export-release "Android Bundle" build/Station.aab
```

5. Use the APK for local installation. Use Play internal testing for the signed bundle. Retain the signing key backup, release version and matching symbols.

## Baked station replacement

Ahmedabad uses `Materials/Baked/ADI_Bake.tscn` and the compressed `ADI_Bake.lmbake` resource. Three 1536 × 1792 layers store indirect light for the platform slabs, track beds, sleepers, steel, frames, benches, signs, accents and warning strips. Direct sunlight, moving shadows and the day cycle remain dynamic. A reflection probe captures the platform area once on Forward+ and Mobile. Compatibility uses the environment to avoid a green cast. A custom `ADI.tscn` overrides the generated kit.

To regenerate the shipped CPU bake after editing the station, run `bash Native/Lighting/rebake.sh` from the project root with Godot 4.7, a graphical session, GCC with OpenMP and Embree 4 development files. This replaces the generated scene and lightmap. The script builds the UV2 charts, traces 32 hemisphere samples per surface texel with up to two diffuse bounces, pads the chart edges and writes Godot LightmapGIData. The bake uses an approximate diffuse reflectance for indirect light. The material shader supplies the final surface colours.

The optional GPU workflow uses `godot --headless --script res://Scripts/Tools/PrepareStationBake.gd` to replace the generated scene with unbaked geometry. Open it in the editor and bake StationLightmap on a supported renderer, then save the scene and generated data together. The game skips the replacement when there is no baked light data.

Import production meshes with non-overlapping UV2, set GI Mode to Static and add a LightmapGI node. Use indirect lighting, a 2048 atlas limit and a neutral sky. Keep the moving sun out of direct baked illumination. Bake using a desktop renderer supporting the editor bake, save the generated lightmap data with the scene and return to Compatibility for deployment. Include a ReflectionProbe with Update Once near the canopy, extents covering the platform centre and shadows disabled. Use the original runtime fallback for devices where baked lighting is unsuitable.

## Device acceptance checklist

- Inspect safe margins on both landscape orientations, gesture and three-button navigation, cutouts and after edge swipes.
- Profile overlapping arrivals with the platform boards, door animations and passenger crowds visible. Record frame pacing, memory, temperature and battery impact on 3–4 GB Android 9 hardware.
- Hold the height buttons while panning, change tilt near platform level, reset, then resume a saved free view. Compare rain on and off with the Ambience slider muted and restored.
- Exercise each train type, the chase camera, platform reservations, the boarding countdown, manual entry and exit clearance and the day report.
- Resume with a train waiting on red, during boarding and after midnight. Confirm saved routes, signals and preferences.
- Check all four audio sliders, PA ducking, volume variation, silent mode and haptics. Keep the signing key and backup separate from the release artifact.
