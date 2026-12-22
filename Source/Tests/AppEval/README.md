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
contain a wrong side detail the scorer cannot see. The 4B is not in the app yet. Its instructions were
patched into the test copy only: "Answer accurately in a few plain sentences. For math or logic, reason briefly first, then give the answer."
