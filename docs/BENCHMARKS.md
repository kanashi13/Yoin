# Benchmarks

Upstream numbers (tinyasr README, model `en-fa`, Persian WER %, second pass beam 4 / streaming greedy):

| Test set | Second pass | Streaming |
| --- | --- | --- |
| FLEURS | 5.87 | 7.23 |
| Common Voice | 14.29 | 15.98 |

Yoin's own measurements (to be filled in; the Phase 0 benchmark was skipped by decision, so these are still unmeasured):

| Metric | Target | Result | Device / version |
| --- | --- | --- | --- |
| Persian WER, clean speech | ~14% | – | – |
| Persian WER, noisy speech | <= 25% | – | – |
| File RTF | <= 0.3 laptop / 0.5 phone | – | – |
| First partial latency | <= 1 s | – | – |
| Peak memory, 30 min file | <= 300 MB | – | – |
| Install size without model | Windows <= 60 MB, APK <= 40 MB | – | – |
