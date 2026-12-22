# Athena Lab 12 | Offline model experiment

Build 10 remains installed separately. Lab uses its own chat and document folder. Its model is derived from the bundled Qwen3-VL-2B-Instruct 4-bit model. The installed model revision is athena-rms-276c1fc1c0d7f6e1.

## Training

Round one used 221 synthetic and developer examples. Round two retrained from the same base with those examples plus 172 more. No private chat history was used. The text decoder supplied 1,149 supervised token positions in round two. The optimizer fitted multiplicative adjustments to the final RMSNorm using teacher forcing, a 64-candidate cross-entropy objective, Adam and bounded scale changes. This updates one vector of 2,048 parameters. 2,037 BF16 values changed after rounding. All other learned tensors were frozen. This does not add inference layers or reduce model size.

The round-one candidate at 60 steps improved its development score but lost two answers on the 48-question regression check. Round two used the 16-step checkpoint. It tied the best tested validation score while retaining the 41/48 regression score. The 32- and 60-step versions each lost a regression answer. The 16-step loss was 1.20 versus 1.67 before fitting. These are training losses over sampled alternatives, not general model perplexity.

## Model scores before assistance from the new tools

| Evaluation | Original weights | Lab weights |
|---|---:|---:|
| 31 validation questions | 16 | 18 |
| 81 new questions | 36 | 37 |
| 48 additional questions | 34 | 35 |
| 48 regression questions | 41 | 41 |

Both models used the original Build 10 planner and greedy CPU decoding under the same limits. A single answer difference on an 81-question sample is weak evidence. The 81-question set uses repeated templates. The scorer also penalizes some acceptable variants, including Czech Republic in place of Czechia.

## App component regression checks

| Fixture | Correct | Local tool | Model |
|---|---:|---:|---:|
| split1 | 31/31 | 16 | 15 |
| split2 | 31/31 | 16 | 15 |
| transfer | 31/31 | 16 | 15 |
| final31 | 31/31 | 9 | 22 |
| mixed81 | 81/81 | 74 | 7 |
| split3 | 41/48 | 6 | 42 |
| split4 | 43/48 | 6 | 42 |

These fixtures were used during development. Several reuse task patterns. The combined result is 289/301. The 31-question transfer set initially scored 28 and final31 initially scored 29. Do not extrapolate the final scores to unfamiliar questions. The larger two 48-question sets show ongoing issues with division expressed in words, reasoning, planetary facts, missing information, and translation.

The tests use the Swift planner and tokenizer. Each tool response is checked by running Store.send in an isolated store. Remaining answers come from the local CPU evaluation engine using the selected weights, greedy decoding, a maximum of 24 output tokens, and supplied conversation history. The scorer ignores capitalization, outer whitespace and trailing periods. It does not grade free-form teaching or evaluate safety. No phone, GPU or hosted model speed comparison was completed. The interactive application can sample different answers.

## Reproduction

From Source, use the cached macOS Release build dependencies described in the parent directory. Run bash Tests/OfflineEval/fit/train.sh for both training rounds. It prints an output directory and leaves the installed app unchanged. The separate build_lab.sh accepts that directory to stage an ad hoc signed test app. The original model is checked before materializing the new weights. The training planner is versioned independently from the app planner. Only run the native helpers against the expected trusted model layout.

The results directory stores predictions and checkpoint files. Each JSON file under results/app includes the questions, expected values, generated answers, source route and match flags. The smaller trained layer is results/round2/norm16.bin.
