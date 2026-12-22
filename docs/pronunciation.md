# Pronunciation: what was tested and what the app claims

## What the app says

After a recording the app says one of two things: it sounds close to the lesson recording, or it can't tell. It also reports silence, very short clips and too much noise. It never shows a score, never says "wrong", and never comments on tones. The rise-and-fall chart is there to look at and isn't graded.

Recordings are compared on the phone and deleted when the learner tries again, moves on, or next opens the app. Speaking never blocks a lesson.

## How it works

`AcousticMatcher` trims silence, turns speech into timbre features (MFCC), and lines them up with the lesson recording (dynamic time warping). It does the same with other phrases in the app. If the target phrase is the closest by a clear margin, that counts as a match. `PronunciationService` falls back to the original scorer if the matcher fails, and any new engine can be added by adopting `PronunciationEngine`.

## Measured results

**No human speech was tested.** The audio is altered copies of the lesson voice, plus Italian, Spanish, Finnish and Portuguese computer voices reading Igbo spelling. Those voices may mispronounce Igbo, so treat the "right phrase" numbers as rough.

| Test (83 phrases each) | Right phrase matched | Wrong phrase accepted |
|---|---|---|
| Lesson voice: slower, faster, lower, higher, noisy | 100% | 0% |
| Alice (Italian) | 42% | 1% |
| Luciana (Portuguese) | 37% | 4% |
| Eddy (Italian) | 36% | 0% |
| Mónica (Spanish) | 18% | 0% |
| Flo (Finnish) | 18% | 1% |
| Rocko (Spanish) | 1% | 0% |

Alice and Mónica were used for tuning; the other four were not. All 20 noise-only clips and the silent clip were rejected. A comparison takes under 0.1 s on a Mac. It was not timed on an iPhone.

A match is therefore fairly trustworthy, but no match means little. That is why the app says "I can't tell" and not "try again".

On every third phrase (28), the original scorer matched 0–4% of right phrases from the other voices it was tried on. On noisy copies of the lesson voice it matched 36% of right phrases and accepted 18% of wrong ones.

## Speech models considered

| Model | License | Finding |
|---|---|---|
| Hypa AI Whisper Small v2 | Apache 2.0 | Tested. See below. |
| Meta omniASR CTC 300M | Apache 2.0 | Lists Igbo. About 1.3 GB. Not run. |
| CLEAR Global w2v-BERT 2.0 Igbo | MIT | Not run. |
| BuzzASR Igbo | MIT | Not run. |
| theelvace Whisper Small Igbo | MIT | About 270 MB when compressed. Not run. |
| Meta MMS 1B | Non-commercial | License rules it out for a commercial app. |

Hypa was asked which of the 83 phrases each clip was:

| Audio | First choice right | In top three |
|---|---|---|
| Lesson recordings | 69% | 89% |
| Lesson recordings, noisy | 67% | 93% |
| Alice | 34% | 59% |
| Flo | 33% | 49% |

It picks the wrong phrase for about 3 in 10 of the lesson recordings themselves, is 967 MB, and takes about 2 seconds a clip on a Mac GPU. Its model card publishes no Igbo accuracy figures. It is not in the app. It was not tested on an iPhone or in a compressed form.

## What would settle it

Record 10 to 20 people, both fluent speakers and learners, saying 20 phrases each, with a fluent speaker marking each one. Then re-tune the matcher and compare the models on that.

To repeat the benchmark (needs ffmpeg and the macOS voices named in the script):

    python3 tools/make_benchmark_audio.py bench
    cd tools/CoreTests && swift run -c release Benchmark ../../bench
