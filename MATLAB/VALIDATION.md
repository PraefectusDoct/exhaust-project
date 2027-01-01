# Hellcat shift-dip validation

The MATLAB project uses a depth-weighted timing estimate for the drop in supercharger whine near a shift. The previous scorer selected the single quietest time bin. The updated scorer averages the times of the deeper parts of the dip, so two nearly equal minima produce a smoother timing estimate.

On the same rendered audio, the spread of mean dip-timing error across 14 shift-timing perturbations fell from **55.00 ms to 32.76 ms**. For the unmodified baseline, mean absolute dip-timing error rose slightly from **25.00 ms to 26.30 ms**. A monotonic level change with no interior dip can still pull the estimate toward one end of the analysis window.

The change was applied to `MATLAB/internal/whineMatchFeatures.m`. The vehicle dynamics, RPM and gear schedules, and shift gain were held fixed. The second recording excerpt was held out of tuning.

## Live regression results

MATLAB R2026a with Signal Processing Toolbox 26.1. All five suites passed with zero failures or skipped assertions.

| Test | Result |
| --- | --- |
| `test_engine_mechanism` | Passed |
| `test_engine_speed` | Passed |
| `test_refinements` | Passed |
| `test_whine_model` | Passed |
| `test_cases.m` | Passed |

The revised metric selected a different first-pull fit. The isolated-whine pitch error fell from about 0.300 to 0.290 semitones, while the full-mix spectral-shape error rose from 3.383 to 3.392 dB. The held-out clip's band error after fitting was 9.172 dB, compared with 9.171 dB under the previous scorer. These measurements describe the comparison objective and fit selection. Validation against synchronized vehicle RPM remains open.
