# Hellcat shift-dip validation

The MATLAB project uses a depth-weighted timing estimate for the drop in supercharger whine near a shift. The previous scorer selected the single quietest time bin. The updated scorer averages the times of the deeper parts of the dip, so two nearly equal minima produce a smoother timing estimate.

On the same rendered audio, the spread of mean dip-timing error across 14 shift-timing perturbations fell from **55.00 ms to 32.76 ms**. For the unmodified baseline, mean absolute dip-timing error rose slightly from **25.00 ms to 26.30 ms**. Before adding the boundary-aware check, a monotonic level change could pull the estimate toward one end of the analysis window.

The change was applied to `MATLAB/internal/whineMatchFeatures.m`. The vehicle dynamics, RPM and gear schedules, and shift gain were held fixed. The second recording excerpt was held out of tuning.

## Boundary-aware shift-dip scoring

The scorer now checks for a prominent trough or an interior peak followed by a steep drop toward the trailing edge. It falls back to the window midpoint for flat and monotonic windows without either feature.

In scratch tests, the boundary-aware check eliminated all four false rejections of the fourth shift from the interior-only check. It matched the previous production scores across all 33 first-pull renders, including the nominal 22.75 ms timing error and the top-five ranking. Synthetic monotonic ramps and shallow ripples still triggered the midpoint fallback. The second recording excerpt stayed out of tuning.

The live change is limited to `MATLAB/internal/whineMatchFeatures.m`. Vehicle dynamics, RPM and gear schedules, and shift gain were unchanged.

## Live regression results after the boundary-aware patch

MATLAB R2026a with Signal Processing Toolbox 26.1. All five suites passed with zero failures or skipped assertions.

| Test | Result |
| --- | --- |
| `test_engine_mechanism` | Passed |
| `test_engine_speed` | Passed |
| `test_refinements` | Passed |
| `test_whine_model` | Passed |
| `test_cases.m` | Passed |

The earlier depth-weighted metric selected a different first-pull fit. The isolated-whine pitch error fell from about 0.300 to 0.290 semitones, while the full-mix spectral-shape error rose from 3.383 to 3.392 dB. The held-out clip's band error after fitting was 9.172 dB, compared with 9.171 dB under the previous scorer. These measurements describe the comparison objective and fit selection. Validation against synchronized vehicle RPM remains open.

The boundary-aware patch preserved the 288-trial whine-model results (2.9251 to 2.6827, with held-out band error changing from 9.252 to 9.172 dB during fitting). The recording regression reported 0.950 spectral similarity and 6.78 dB waveform fit.

## Windows MATLAB R2025b compatibility

Engine Preview uses a thread-compatible resampler for RPM estimation, calibration, and simulation clips. This avoids the thread-worker error from the MEX-backed resampling path in MATLAB R2025b with Signal Processing Toolbox 25.2.

On the machine that reproduced the error, Engine Preview reconstructed the default 0–3.2 s selection of `sounds.mp3` in 195 windows with 0.950 spectral similarity. The resampler matched foreground MATLAB `resample` within 2.22e-15 over 15 rate and length checks. `test_cases.m` (including the new background-pool check) and `test_engine_speed` passed.
