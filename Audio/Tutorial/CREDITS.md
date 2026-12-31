# Ahmedabad tutorial speech

The English narration is AI-generated with the Kokoro v1.0 neural text-to-speech model, using its af_heart voice. Each mono Ogg Vorbis clip is rendered offline. The game ships the clips and does not need an inference engine, API key or network connection.

## Updating lines

The source is the title and message in each tutorial step in Scripts/UI/Tutorial.gd. Live demonstrations speak only their message. Keep each call on a single line. The game and generator use the first 16 hexadecimal digits of the SHA-256 digest of the title, a newline and the message in UTF-8. Editing one line gives that recording a new filename.

To regenerate changed lines, install kokoro-onnx 0.5.0 and soundfile in a separate Python environment. Download kokoro-v1.0.int8.onnx and voices-v1.0.bin from the [Kokoro ONNX model release](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0) outside the project. Run the following from the project root.

```sh
python Tools/narrate_tutorial.py /path/to/model-directory
```

The generator skips existing recordings. To change pronunciation without changing the text, edit the substitutions in the generator and remove the affected recordings before regenerating. Godot imports the new Ogg files when the project opens.
