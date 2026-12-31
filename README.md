# coreml-stt

Speech to text on a Mac's own chip, for a program in any language. It is one small Swift
program: audio in through standard input, text out through standard output. It uses Core ML,
with no ONNX runtime and no microphone access of its own.

It can run a Parakeet model through [FluidAudio](https://github.com/altic-dev/FluidAudio)
(locally, no network), or send audio to the [FluidVoice](https://github.com/altic-dev/FluidVoice)
app on this Mac if its local API is on.

## Use

```sh
swift build -c release
.build/release/coreml-stt --engine mini  <Parakeet Mini folder>
.build/release/coreml-stt --engine pico  <Parakeet Pico folder>
.build/release/coreml-stt --engine v2    <Parakeet v2 folder>
.build/release/coreml-stt --engine v3    <Parakeet v3 folder>
.build/release/coreml-stt --engine fluidvoice [--port 47733]
.build/release/coreml-stt <Parakeet Mini folder>   # same as --engine mini
```

`mini`, `pico`, `v2` and `v3` load Core ML models from a local folder. `fluidvoice` uses the
speech model chosen in the FluidVoice app over `http://127.0.0.1:47733` (or the port you give).
It never connects to anything but this Mac.

No model is included. FluidVoice downloads Parakeet Mini (English, 242 MB, CC-BY-4.0) to
`~/Library/Application Support/FluidAudio/Models/fluid-parakeet-mini-coreml`. `v2` and `v3` need the files as this
version of FluidAudio names them (`JointDecision.mlmodelc`); newer v3 downloads differ. Only `mini` and `fluidvoice`
have been tried.

| Direction | What |
| --- | --- |
| out, once loaded | `{"ready":true}` |
| in, per sentence | sample count as UInt32, then that many Float32 samples, 16 kHz mono, all little endian |
| out, per sentence | `{"ms":38.2,"text":"open safari"}` or `{"error":"…"}` |

Each answer is one line. Closing standard input ends the program. Finding where a sentence
starts and ends is left to the caller. A zero-sample sentence gives an empty text.

## As a server

With `--serve <port>` in front, the same engines answer at an address on this Mac, the way
OpenAI's speech route does. Any program that takes such an address can use them:

```sh
.build/release/coreml-stt --serve 47800 --engine mini <Parakeet Mini folder>
.build/release/coreml-stt --serve 47800 --engine fluidvoice
curl http://127.0.0.1:47800/v1/audio/transcriptions -F file=@speech.wav
```

It takes WAV files with 16 kHz mono sound in 16 bits, answers `{"text":"open safari"}`, and lists its
one model at `/v1/models`. It can only be reached from this Mac, and web pages are refused.

## Check

`pipe-check` starts the program as another app would and sends it every `NAME.wav` that has a
`NAME.txt`.

```sh
.build/release/pipe-check <clips folder> -- .build/release/coreml-stt --engine mini <Parakeet Mini folder>
```

On an M3 Max, 30 short commands in two macOS voices gave 58 of 60 exactly right with `mini`, about 40 to 60 ms there and
back (median). Computer voices are easy: this shows that the pipe works, not how well it hears people.
The first start can take 12 s while Core ML prepares the model, later ones under half a second.

## License

Apache-2.0.
