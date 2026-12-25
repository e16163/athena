# AppEval

Runs questions through the real `Store`, planner and MLX engine on the GPU, in a throwaway data
folder, with all network access denied by `sandbox-exec`.

    bash Tests/AppEval/run.sh TutorModel /tmp/out dev sealed sealed2 chat
    python3 Tests/AppEval/score.py /tmp/out/*.out.json --misses

Needs a Release build of KythoriDesktop in DerivedData.

| Set | Build 12 | Build 14 |
|---|---:|---:|
| dev (77, used for tuning) | 56 | 71 |
| sealed (76) | 59 | 73 |
| sealed2 (50, harder) | 32 | 44 |
| **Total** | **147/203 (72.4%)** | **188/203 (92.6%)** |
| Replies that second-guess or run on | 44 | 1 |
| Median / mean reply | 2.07 s / 3.69 s | 0.46 s / 0.78 s |

What changed: original Qwen weights instead of the fitted final norm (which lowered chat accuracy),
"Admit uncertainty" removed from the system prompt, no repetition penalty, greedy decoding.

Limits: the scorer matches patterns, so it can pass an answer with a wrong side detail. Read the
answers. The sealed sets have now been read and used to choose between wordings, so they are
regression tests from here on. Write new questions for the next honest score. Mac only.

## Qwen3.5 comparison (2026-12-22, Mac M5, network denied)

`sealed4` was unseen when first run; everything here has now been read, so write new questions for the next honest score.

| sealed4, 60 questions | Correct | Median reply |
|---|---|---|
| Qwen3-VL-2B (shipping) + everyday tools | 54 | 418 ms |
| Qwen3.5-2B + everyday tools | 54 | 666 ms |
| Qwen3.5-4B + everyday tools, neutral instructions | 59 | 1132 ms |

Qwen3.5-4B over dev, sealed, sealed2, sealed3 and sealed4: 319/323. Passing answers were also read by hand; some
contain a wrong side detail the scorer cannot see. Those runs had no speed helper.

## Build 15 (Mac: Qwen3.5-4B + MTP helper)

| sealed7, 60 questions, first run, no tuning afterwards | Correct | Median reply | Mean reply |
|---|---|---|---|
| Build 14 | 54 | 588 ms | 953 ms |
| Build 15 | 58 | 836 ms | 888 ms |

Over the seven earlier sets, some used for tuning, Build 15 scored 433/443. The helper made replies about 24% faster
on 18 mixed questions, but it can change wording. Asking for short answers everywhere cut the median to about 350 ms
and broke reasoning, so only plain fact questions get that hint. Photos: 10/10 simple checks. Peak memory about 5.2 GB.
All seven sets have now been read, so write new questions for the next honest score.

## Build 16

- sealed8 first run, same conditions: 57/60 for both Build 15 and the Build 16 candidate; median reply 1001 ms and 793 ms.
  After fixing the misses found there it is 58/60, which is not an unseen score.
- sealed to sealed7 plus dev: 495/503 (Build 15: 491/503). These have all been used for tuning.
- `code.py` runs the Python that Athena writes: 14/14 tasks (Build 14: 8/14). One task was fixed after a first run of 13/14.
- Seventh message of a chat: first text in 72 ms, was 1871 ms. The stock chat template broke cache reuse; see `prepare_mac_model.py`.
- The Mac model keeps 24,000 characters of conversation and can write 4,096 tokens. The iPhone limits are unchanged.
