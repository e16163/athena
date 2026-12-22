# Athena 0.5 · Offline assistant for iPhone and Apple silicon Mac

The iPhone and desktop Xcode projects share the chat engine. The archive intentionally excludes large weights, compiled products, personal chats and credentials. The development Mac has a staged copy of the weights. Original 0.3 benchmarks refer to the earlier lookup engine and forced-choice tests only.

The product is Athena. The original project, schemes, bundle identifiers, data directory and resource filenames keep Kythori compatibility so existing installs retain their history. Use the Xcode projects for full MLX and vision functionality. The desktop Release scheme includes the separate developer benchmark. Read Athena-Evaluation.md for measured limitations and actual model comparisons. In-app inference is entirely local. OnlineRun.json is a developer test only.

## Build

Use Xcode with the iOS 26 or newer SDK and a toolchain compatible with MLX Swift LM 3.33.0. From Source, run python3 prepare_model.py once on a connected development Mac. This downloads the model snapshot, checks the weight file against repository metadata and records hashes. Run python3 prepare_model.py --verify to check staged files. Keep the source folder intact. Resolve dependencies in Xcode. XcodeGen is only needed to regenerate project files.

- For iPhone, open Kythori.xcodeproj, choose the Kythori scheme and use Product → Archive. The optional bash archive.sh also checks the bundled assets and signature. The development team and ID match the prior TestFlight build.
- For Mac, open KythoriDesktop.xcodeproj and build the KythoriDesktop scheme. Use the app named Athena. The separate KythoriProbe target runs developer tests. The older standalone build.sh intentionally builds the minimal Apple-only version without SwiftMath or MLX.
- Model data comes from https://huggingface.co/mlx-community/Qwen3-VL-2B-Instruct-4bit . The development copy uses revision 9c4f5209e57b31f4b9dfba735de3fb983739c9cc. The 1,782,040,921-byte weight file is bundled into the app. Build tools require internet on first setup. The app code uses local files for inference. No hosted inference endpoint, web browsing, live weather or live business listings are included.
- Dependencies include https://github.com/ml-explore/mlx-swift-lm , https://github.com/huggingface/swift-transformers and https://github.com/mgriebling/SwiftMath . Check model and dependency license requirements before distribution.

## Using Chat

The installed Mac app (`Source/install_mac.sh`) uses Qwen3.5-4B, four bits, plus a small MTP helper that speeds up replies; `Source/prepare_mac_model.py` fetches both from mlx-community (Apache-2.0). The iPhone app and plain Xcode builds use the smaller model described next.

Chat defaults to Qwen3-VL-2B-Instruct, quantized to four bits, when its files are available. It accepts text and a photo. It loads lazily. Under memory or thermal pressure, or if initialization fails, it can fall back to Apple's on-device model. The composer shows the preferred engine. Read each answer's label for the actual path. The Apple path uses optical character recognition only. The iPhone Plus menu and Mac toolbar let you switch engines. The Science quiz mode still uses Apple. New conversations reset to Chat.

Chat uses a calculator for standalone expressions, presents local listings directly and provides checked context or source text to the model when available. A failed generation can show a labeled local result or a guided exercise instead. Vector lab is a separate, limited four-step exercise. File search returns excerpts. Ask files limits the model to matching passages. The outputs can still be wrong. Local place results are incomplete and use approximate centers. See DATA.md for coverage and import format.

Prior messages have a bounded context. For simple text follow-ups a completed session can be reused when the previous reply ID and instructions match and the character budget allows. Otherwise the engine reconstructs recent user and assistant turns. Long responses can end at the 1,024-token limit. Use Continue answer or ask for more. Diagrams support 2D vectors and short flow charts. Math is a subset of LaTeX. Unsupported formulas can render poorly.

One attached photo is resized locally. Explicit references to a photo can reuse an attachment within six recent messages. Chat JSON including JPEGs persists under Application Support/KythoriLocal. It has no extra app-level encryption. Sharing exports text and sources. Clearing file excerpts does not erase messages, attachments or imported place packs.

## Verification

Run node Tests/tutor.cjs for prompt and arithmetic regressions, and python3 Tests/check_packaging.py for a packaging fixture. The fixture uses dummy bytes. On Mac run swiftc -j 1 Shared/*.swift Tests/Test.swift -o test && ./test and swiftc -j 1 Shared/{Search,Places}.swift Tests/PlacesCheck.swift -o places && ./places from Source. Tests are not proof of general accuracy.

KythoriProbe starts fresh conversations in a temporary directory. It writes KythoriChatProbe.json in the user's Application Support folder. Fields are requested engine, question, route label, answer, elapsed milliseconds and first text milliseconds. A dash means there was no measured generated text. Inspect the actual route before comparing. The runner stops at serious thermal pressure and cannot measure iPhone speed. Reject fabricated live claims and separately assess factual correctness, relevance and following instructions. Test with airplane mode and Wi-Fi disabled on a physical device before claiming full device support.

## Development and evaluation

Start with Source/Tests/AppEval, which tests the real engine offline. Build 14 uses the original Qwen weights; the fitted layer from Lab 12 lowered chat accuracy and is no longer used. Install on this Mac with `bash Source/install_mac.sh`.

From Source, run node Tests/tutor.cjs, node Tests/clock.cjs, node Tests/retrieval.cjs and node Tests/performance.cjs. Run node Tests/fit-context.cjs to rebuild the auxiliary retrieval model. Test inputs are synthetic. Treat any examples that affected development as regression tests.

The Probe executable runs the same 18 questions for Qwen and Apple followed by 27 additional Qwen audit turns. Outputs are in Application Support as KythoriChatProbe.json and AthenaAudit.json. Run node Tests/chat-report.cjs ../Evaluation/DeviceRuns.json --review to view the recorded paired comparison. Fields after the first six are cache status, visible Qwen output re-encoded with the tokenizer after generation, and sampling mode. Copy results before repeating a mode.

The 1.7 GB model is omitted from the ZIP. Stage it before building as described above. The end-user app includes the model when built with these resources. Avoid pasting credentials into the project or committing model data. Legacy standalone scripts are for the older minimal Apple-only target.
