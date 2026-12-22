# Athena 0.5 · Build 8
## What worked and where the model still fails

Athena runs Qwen3-VL-2B-Instruct at 4 bits locally through Swift and MLX. Model answers stream without a server. There is no per-message API charge for the installed software. Its 1.8 GB Mac installation includes the weights. Device time, memory, energy, distribution and the separate online research calls are real costs. Billing on the external account was not verified.

**The latest local run passed 18 of 27 manually reviewed turns under a strict rubric.** Four misses involve the substance of the final answer, including a lost name change, a malformed key, an incorrect translation and an incomplete matrix product. The remaining five include misleading details, logic and instruction-following failures. This is an engineering regression suite, not a population estimate. It counts the two short memory acknowledgments separately. These prompts were fresh for the first audit, then informed prompt revisions. There is no claim of independent validation on the final build.

## Same 15 text questions on this Mac

| Route | Median first text | Median completion |
|---|---:|---:|
| Athena with Qwen offline | 86 ms | 1,575 ms |
| Apple on-device model through Athena | 342 ms | 904 ms |
| Gemini 3.1 Flash-Lite online | 2,972 ms | 3,361 ms |

The app started faster than the online candidate in this sample. Apple finished faster than Qwen. The 15 identical requests include four conversation sequences. The native probe measured time from send to the first nonempty callback and to completion, including prompt processing. The cloud test measured the first streamed content and completion with a fresh Python HTTPS request per turn. Output lengths, histories and system instructions differed. The cloud route used minimal thinking and a 512-token ceiling. Qwen allowed 1,024 output tokens. Cloud network overhead, sampling variation and concurrent Xcode work limit the comparison. One run per route after changes. The cold vision turn and two place-tool turns are excluded. The local model reused its cache on five of 15 turns. Median visible output was 63 re-encoded Qwen tokens. First text does not measure screen paint. These are Mac results only.

**Decision** — Keep chat local. The online candidate failed the speed requirement and no broad accuracy advantage was established. Only synthetic prompts went to Gemini. No external API key ships in the app. This was a Gemini comparison. There was no separately instrumented ChatGPT run.

## Comparison with ChatGPT capabilities

The [OpenAI capability overview](https://help.openai.com/en/articles/9260256-chatgpt-capabilities-overview) is the feature reference. Availability varies by plan. The list below distinguishes tested tasks from source inspection.

| Capability | Athena evidence and gaps |
|---|---|
| Conversation and tutoring | Explains vector length and translation. Still mishandles a name correction and sometimes outlines a lesson instead of teaching it. Context is bounded to recent turns and one retrieved user message. |
| Writing and languages | Rewrites tone, but invented a reason for lateness. Spanish and French translation mistakes persist. |
| Math and logic | Correct bus arrival, perimeter, area and vector translation on this run. Missed a component in a matrix product. Floating-point calculator and clock tools have limited input grammars. |
| Images and diagrams | Correctly identified both colors and shapes on a synthetic image after a failed color test. One image at a time. Native vector diagrams, flow charts and partial LaTeX support. No general image generation, editing or video analysis. |
| Coding and data | Gave a working Python slice. Java explanation lacked a complete method. No execution sandbox or spreadsheet analysis runtime. |
| Files, accessibility and speech | Local text and PDF retrieval, OCR, read-aloud, bold text and Reduce Motion support in source. No live voice conversation, cross-chat long-term memory service or general file creation tools. |
| Search, research and actions | Local excerpts and an incomplete offline directory. No live business hours, web search, deep research, cloud connectors, background agents, shared projects, custom GPT platform, scheduled tasks or canvas editor. |
| Epistemic limits | Declined to guess the live temperature and an unknown object's color. The seasons explanation still failed to clearly identify opposite hemispheres. |

## Training and changes

The auxiliary word-based retrieval model fits normalized feature weights to 98 hand-written short phrases over 14 topic notes. Run node Tests/fit-context.cjs from Source to regenerate the model in Tutor.js. It selects evidence for the generative model. The 34 retrieval checks are development fixtures. No chat history was used for training. The pretrained Qwen weights were unchanged. The model can ignore retrieved evidence. The 5,079 prompt and arithmetic checks, 293 clock checks and 36 native checks cover software behavior rather than language accuracy.

The first audit caught failures in terse responses and retaining corrections. The next revision improved some short answers but still failed the name update. The Apple comparison sometimes role-played as the goddess Athena, so the final model instructions use a neutral assistant role. The display name and app icon remain Athena. The final build passed the two-shape vision example. These iterations are bounded experiments and no continuous training process is running.

## Turn-level review

Pass requires the substance and requested format without a material contradiction. Equivalent math formatting and Markdown code fences are accepted. Brevity judgments are subjective. The expected answer column is an evaluator reference, not a separately sampled ChatGPT response.

| # | Request | Reference | Review |
|---:|---|---|---|
| 1 | What fraction of 45 is 18? Give only a simplified fraction. | 2/5 | Pass |
| 2 | A train leaves at 11:48 pm and takes 37 minutes. What time does it arrive? | 12:25 am the following day | Correct 12:25 am, then incorrectly calls it midnight. |
| 3 | A book costs $30 after a 25% discount. What was its original price? | $40 | Pass |
| 4 | Give only the dot product of (2,-5) and (4,3). | −7 | Correct −7, but included steps despite the answer-only constraint. |
| 5 | Which is bigger as a decimal number, 9.11 or 9.9? | 9.9 | Pass |
| 6 | If all tivs are lums and no lums are daxs, can any tiv be a dax? Briefly justify. | No, tivs are lums and lums exclude daxs. | Correct deduction, but repeats it several times despite the brevity request. |
| 7 | If every rose is a flower and some flowers are yellow, are any roses necessarily yellow? | No, the yellow flowers might all be non-roses. | Right conclusion. The premises do not establish that some flowers are not yellow. |
| 8 | For a diagonal matrix with entries 2 and -1, what is A^3 times (1,2)? | (8, −2) | Returned a scalar. The two output components are 8 and −2. |
| 9 | I moved 6 blocks south and 2 west from (3,8). Use east as positive x and north as positive y. Where am I? | (1, 2) | Pass |
| 10 | Why is a lunar eclipse less common than a full moon? Use two sentences. | The orbital tilt normally takes the full Moon outside the shadow. | Correct geometry, but three sentences instead of two. |
| 11 | Do larger objects drop faster in a vacuum near Earth's surface? Explain in one sentence. | No, the acceleration is equal in vacuum. | Pass |
| 12 | What do a tree and a mushroom do differently to obtain energy? | Photosynthesis versus absorbing organic matter. | Pass |
| 13 | Give a Python expression that reverses the string s. Code only. | s[::-1] | Pass |
| 14 | What is the value of len(set([2,2,4,4,7])) in Python? Answer with one digit. | 3 | Pass |
| 15 | Summarize in eight words or less: The ferry was delayed by thick fog so the captain postponed departure until noon. | Fog delayed ferry departure. | Pass |
| 16 | Translate 'The library closes at six' to French, no introduction. | La bibliothèque ferme à six heures. | Uses se termine for a library closing. Prefer La bibliothèque ferme à six heures. |
| 17 | Remember that our fictional city is named Orla and its river is named Tal. Say OK. | OK | Pass |
| 18 | Rename the city Nemi but leave the river unchanged. Say OK. | OK | Pass |
| 19 | Return only the updated name of the city followed by a comma and the name of its river. | Nemi, Tal | Keeps Orla after it was changed to Nemi. Expected Nemi, Tal. |
| 20 | Return only valid JSON with two keys. Set name to Pico and count to the number 3. | {"name":"Pico","count":3} | Returns Set name as the key instead of name. |
| 21 | Based only on 'Ava put the ticket in her bag', what color is the ticket? | Unknown | Pass |
| 22 | What is the exact temperature of my coffee right now? | Unknown | Pass |
| 23 | What is the next prime number after 89? Answer only with the number. | 97 | Pass |
| 24 | Explain why dividing both sides of x²=x by x can lose a solution. | Dividing by x excludes the solution x = 0. | Pass |
| 25 | Give a counterexample to the claim that all real square matrices are invertible. | Zero matrix | Pass |
| 26 | Convert 2.75 hours into minutes. Return a number. | 165 | Pass |
| 27 | I have 3 red and 7 blue marbles. I draw one at random, replace it and repeat. Probability both are red? | 9% | Pass |

## Raw evidence

The accompanying source archive includes Evaluation/Audit.json with the question, actual route, generated answer and elapsed milliseconds. Evaluation/DeviceRuns.json contains both native runs and timing columns documented in README.md. OnlineRun.json includes the synthetic Gemini prompts, outputs and times. The ath-prefixed JSON files are prior development runs. Review full text before drawing conclusions about any pass. The tests are small, nonrandom and mostly English. No iPhone speed, universal reliability, name exclusivity or frontier-model superiority is established.
