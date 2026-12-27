# coreml-stt

Speech to text on a Mac's own chip, for a program in any language. It is one small Swift
program: audio in through standard input, text out through standard output. It uses Core ML,
with no ONNX runtime, no network and no microphone access of its own.

It runs [FluidVoice](https://github.com/altic-dev)'s Parakeet Mini (English, 242 MB, CC-BY-4.0)
through their fork of [FluidAudio](https://github.com/altic-dev/FluidAudio) (Apache-2.0).
The model is not included: FluidVoice downloads it to
`~/Library/Application Support/FluidAudio/Models/fluid-parakeet-mini-coreml`.

## Use

```sh
swift build -c release
.build/release/coreml-stt <Parakeet Mini folder>
```

| Direction | What |
| --- | --- |
| out, once loaded | `{"ready":true}` |
| in, per sentence | sample count as UInt32, then that many Float32 samples, 16 kHz mono, all little endian |
| out, per sentence | `{"ms":38.2,"text":"open safari"}` or `{"error":"…"}` |

Each answer is one line. Closing standard input ends the program. Finding where a sentence
starts and ends is left to the caller.

## Check

`pipe-check <coreml-stt> <Parakeet Mini folder> <clips>` starts the program as another app would
and sends it every `NAME.wav` that has a `NAME.txt`. On an M3 Max, 30 short commands in two
macOS voices gave 58 of 60 exactly right, 40 to 60 ms there and back (median). Computer voices are easy:
this shows that the pipe works, not how well it hears people. The first start took 12 s while
Core ML prepared the model, later ones under half a second.

## License

Apache-2.0.
