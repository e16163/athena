# Athena 0.5

Athena is a chat assistant for iPhone and Apple silicon Macs. The model runs on the device, and the app makes no network calls to answer. It has no web browsing, live weather or live business listings.

The iPhone and Mac apps share one chat engine. The project was first called Kythori. The Xcode projects, schemes, bundle identifiers and data folder keep that name so existing installs keep their history.

[Athena-Evaluation.md](Athena-Evaluation.md) has the measured limits and model comparisons. The 0.3 benchmarks cover the earlier lookup engine and forced-choice tests only.

## Build

You need Xcode with the iOS 26 SDK or newer, and a toolchain that works with MLX Swift LM 3.33.0. The model weights are not in this repo. From `Source`, download and check them once:

```sh
python3 prepare_mac_model.py
bash stage_combo.sh
```

The first command downloads the 4B model and a small helper model that speeds up replies. The second checks both and stages them with the `r7control` adapter, which is in the repo.

- **iPhone:** open `Kythori.xcodeproj`, choose the Kythori scheme and choose Archive from the Product menu. `bash archive.sh` also checks the bundled files and signature.
- **Mac:** run `bash install_mac.sh`, or open `KythoriDesktop.xcodeproj` and build the KythoriDesktop scheme. The app is named Athena.

`build.sh` builds an older, smaller version that uses only Apple's model. You only need XcodeGen to regenerate the project files.

## Models

| Model | Used for |
| --- | --- |
| Qwen3.5-4B, 4-bit, with the `r7control` adapter | iPhone and Mac since build 20 |
| [Qwen3-VL-2B-Instruct, 4-bit](https://huggingface.co/mlx-community/Qwen3-VL-2B-Instruct-4bit) at revision `9c4f5209e57b31f4b9dfba735de3fb983739c9cc` (1,782,040,921 bytes) | the older setup and the developer probe |
| Apple's on-device model | fallback, and Science quiz mode |

The Qwen3.5 model and its helper come from mlx-community under Apache-2.0. The apps also use [mlx-swift-lm](https://github.com/ml-explore/mlx-swift-lm), [swift-transformers](https://github.com/huggingface/swift-transformers) and [SwiftMath](https://github.com/mgriebling/SwiftMath). Check the model and library licenses before you distribute a build.

## Using chat

Qwen accepts text and one photo at a time. If it can't load, or the device is short on memory or too hot, Athena can switch to Apple's model, which only reads text in photos. The label on each answer says which model wrote it. You can switch models from the Plus menu on iPhone or the toolbar on Mac.

- A calculator handles standalone arithmetic. Local listings are shown directly, without the model.
- **File search** returns excerpts. **Ask files** answers from matching passages only.
- **Vector lab** is a separate four-step exercise.
- Diagrams support 2D vectors and short flow charts. Math supports part of LaTeX, and some formulas render badly.
- Replies stop at 1,024 tokens. Use **Continue answer** for more.
- Follow-up questions can use a photo from the last six messages. Older messages drop out of the model's context.

Answers can be wrong. Local place results are incomplete and use approximate locations. [DATA.md](DATA.md) describes the coverage and import format.

Chats and photos are saved as JSON in `Application Support/KythoriLocal`. The app adds no encryption of its own. Sharing a chat exports its text and sources. Clearing file excerpts does not delete messages, attachments or imported place packs.

## Test

Run these from `Source`:

```sh
node Tests/tutor.cjs
node Tests/clock.cjs
node Tests/retrieval.cjs
node Tests/performance.cjs
python3 Tests/check_packaging.py
swiftc -j 1 Shared/*.swift Tests/Test.swift -o test && ./test
swiftc -j 1 Shared/{Search,Places}.swift Tests/PlacesCheck.swift -o places && ./places
```

`Tests/AppEval` tests the real engine offline. `node Tests/fit-context.cjs` rebuilds the retrieval model. Test inputs are synthetic, and passing tests don't show that answers are accurate in general.

### Compare the models

The KythoriProbe target asks Qwen and Apple's model the same 18 questions, then gives Qwen 27 more. It writes `KythoriChatProbe.json` and `AthenaAudit.json` to Application Support. Copy them before you run it again.

Each result has the requested model, question, answer label, answer, total time and time to first text in milliseconds. A dash means no generated text was measured. Check the label before you compare, because the app may have switched models. The probe stops if the Mac gets too hot, and it can't measure iPhone speed.

To view the recorded comparison:

```sh
node Tests/chat-report.cjs ../Evaluation/DeviceRuns.json --review
```
