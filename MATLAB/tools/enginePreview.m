% Compare the first Challenger recording with its reconstruction.
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'internal'));
recording = fullfile(engineAudioFolder(),'sounds.mp3');
sectionSeconds = [0 3.2];        % First Challenger reference only
frameMs = 65;                    % Analysis window in milliseconds (0 = one steady fit)
maxTones = 48;                   % Initial single-band fallback budget
peakFloorDb = -55;                % Relative to the strongest peak in the band
bandHz = [30 20000];
% Each row: [elapsed seconds, pitch multiplier, amplitude multiplier].
curve = [0 1 0.7; 0.4 1 0.7; 1.8 1.5 1; 2.0 1.15 0.8; 3 1.6 1];
playback = "compare";            % "compare", "reference", "reconstruction", "steady", "sweep", "none"
volume = 0.25;                   % Peak playback level, 0 to 1
refinement = struct('LowBandTones',48,'HighBandTones',64, ...
    'ResidualPasses',2,'UseAmplitudeModulation',true, ...
    'NoiseMix',.25,'HighNoiseMix',.6);

[result,section] = runEnginePreview(recording,sectionSeconds,maxTones,peakFloorDb,bandHz,curve,frameMs,refinement);
fprintf('%s, %.2f to %.2f s | spectral similarity %.3f | waveform fit %.1f dB\n', ...
    recording,sectionSeconds,result.spectralSimilarity,result.fitSNRdB);
fs = result.Fs;
preview = previewAudio(result,playback,volume);
if ~isempty(preview)
    sound(preview,fs);
end
