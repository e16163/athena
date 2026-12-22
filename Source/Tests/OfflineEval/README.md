# Athena Build 10 offline evaluation

Run from Source on the development Mac after a Release build of KythoriDesktop and KythoriProbe with their cached packages. Use the bundled Qwen3-VL-2B-Instruct 4-bit model. No cloud model or private chats are used.

```sh
python3 Tests/OfflineEval/score.py blind oldblind newblind repeatold repeatnew
bash Tests/OfflineEval/evaluate.sh
```

The first command scores archived outputs. The second rebuilds the evaluator and writes new outputs to a temporary directory printed at startup. The C++ runner expects the exact trusted weight layout supplied by prepare_model.py. Never feed it arbitrary model files or offset tables.

## Design

- 32 development questions for prompt and repetition penalty selection. The first 64 additional questions became development data after error analysis. The files are dev.txt and test.txt.
- 24 open chat and recall prompts for qualitative review, including prior failures. They have no automatic accuracy score. Outputs are capped at 60 tokens.
- 48 fresh short questions in blind.txt for the final comparison. They were written for this project and share task patterns with development prompts. They were excluded from tuning until after the final candidate was frozen. They are now regression tests.
- Each line has a category, expected string, and a sequence of alternating messages separated by a tilde. Only the messages are supplied to the model. The scorer ignores case, surrounding whitespace and trailing periods, and compares JSON objects after parsing. Other extra words count as errors. The 16-token limit on final scored prompts is short enough that verbose answers can be cut off.
- The Swift encoder invokes the local turn planner and tokenizer. The CPU evaluator runs the language layers with greedy decoding and a 100-token repetition window. Build 9 uses 1.08. Build 10 uses 1.0 for constrained outputs and 1.08 for normal chat. Normal interactive chat samples, so outputs can differ. The harness supplies curated prior messages. It does not exercise the full app, rerouting, visual encoder, streaming display, Metal, or phone memory behavior.
- Each run uses batches of 32 and 16 with shared prefix computation. Timing starts after tokenization and includes model execution until decoding ends. The reverse run repeats inference in the opposite order. These are batch timings, not single-message latency.

## Frozen comparison

| Build | Matches | Output tokens | Run 1 | Reverse run |
|---|---:|---:|---:|---:|
| 9 | 35/48 | 129 | 9.93 s | 10.12 s |
| 10 | 41/48 | 76 | 6.01 s | 6.00 s |

The improvement includes better format compliance. Some previously correct but verbose answers now match. Average time to first token per batch stayed near two seconds. Remaining misses include a planetary fact, equation solving, directions, two other reasoning prompts, a quoted code result, and a mistranslation. There is no direct comparison to hosted systems. Model weights were unchanged.
