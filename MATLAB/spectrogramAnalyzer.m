function specData = spectrogramAnalyzer(fileName, noiseFloorDb, t1Start, t1End, t2Start, t2End, spectrumTime, showPlots)
% spectrogramAnalyzer
%
% Full-file usage:
%   spectrogramAnalyzer
%   spectrogramAnalyzer("file.mp3", -60)
%   spectrogramAnalyzer("file.mp3", -60, [], [], [], [], [])
%
% Two-section comparison usage with cross section:
%   spectrogramAnalyzer("file.mp3", -60, 2, 4, 10, 12, 2)
% Single section, text-only:
%   data = spectrogramAnalyzer("file.mp3", -60, 2, 4, [], [], 3, false);
%
% Inputs:
%   fileName     = audio file name
%   noiseFloorDb = values below this relative dB level are floored
%   t1Start      = start time of first section, seconds
%   t1End        = end time of first section, seconds
%   t2Start      = start time of second section, seconds
%   t2End        = end time of second section, seconds
%   spectrumTime = outputs F / A in a cross-section of time

    if nargin < 1 || isempty(fileName)
        [file, path] = uigetfile({'*.mp3;*.wav;*.m4a', ...
            'Audio Files (*.mp3, *.wav, *.m4a)'});
        if isequal(file, 0)
            specData = [];
            disp("No file selected.");
            return;
        end
        fileName = fullfile(path, file);
    end

    if nargin < 2 || isempty(noiseFloorDb)
        noiseFloorDb = -80;
    end

    if nargin < 3, t1Start = []; end
    if nargin < 4, t1End = []; end
    if nargin < 5, t2Start = []; end
    if nargin < 6, t2End = []; end
    if nargin < 8, showPlots = true; end
    if xor(isempty(t1Start),isempty(t1End)) || xor(isempty(t2Start),isempty(t2End)) || ...
            (~isempty(t2Start) && isempty(t1Start))
        error("Supply both start and end times for each selected section.");
    end
    validateattributes(noiseFloorDb,{'numeric'},{'scalar','real','finite','<',0});

    if nargin < 7
        spectrumTime = [];
    end

    compareMode = ~isempty(t1Start) && ~isempty(t1End) && ...
                  ~isempty(t2Start) && ~isempty(t2End);

    % Read audio
    [audio, Fs] = audioread(fileName);

    % Convert stereo to mono
    if size(audio, 2) > 1
        audio = mean(audio, 2);
    end

    % Normalize
    audio = audio ./ max(abs(audio) + eps);

    totalDuration = length(audio) / Fs;

    % Spectrogram settings
    windowLength = 2048;
    overlapLength = round(0.75 * windowLength);
    nfft = 4096;
    window = hann(windowLength, "periodic");

    if showPlots
        fig = figure("Name", "Spectrogram Analyzer", "NumberTitle", "off");
    end

    if compareMode
        % Clamp requested times to the file duration
        t1Start = max(0, t1Start);
        t1End = min(totalDuration, t1End);
        t2Start = max(0, t2Start);
        t2End = min(totalDuration, t2End);

        if t1End <= t1Start
            error("First time range is invalid. t1End must be greater than t1Start.");
        end

        if t2End <= t2Start
            error("Second time range is invalid. t2End must be greater than t2Start.");
        end

        [audio1, time1] = extractAudioSegment(audio, Fs, t1Start, t1End);
        [audio2, time2] = extractAudioSegment(audio, Fs, t2Start, t2End);

        axSpec1 = []; axSpec2 = [];
        if showPlots
            tiledlayout(2, 2);

            % First waveform
            axWave1 = nexttile;
            plot(axWave1, time1, audio1);
            xlabel(axWave1, "Original Time [s]");
            ylabel(axWave1, "Amplitude");
            title(axWave1, sprintf("Waveform: %.2f s to %.2f s", t1Start, t1End));
            grid(axWave1, "on");

            % Second waveform
            axWave2 = nexttile;
            plot(axWave2, time2, audio2);
            xlabel(axWave2, "Original Time [s]");
            ylabel(axWave2, "Amplitude");
            title(axWave2, sprintf("Waveform: %.2f s to %.2f s", t2Start, t2End));
            grid(axWave2, "on");

            % First spectrogram
            axSpec1 = nexttile;
            axSpec2 = nexttile;
        end
        specData.section1 = plotSpectrogramPanel( ...
            axSpec1, audio1, Fs, time1(1), noiseFloorDb, ...
            window, overlapLength, nfft, ...
            sprintf("Spectrogram: %.2f s to %.2f s", t1Start, t1End));

        % Second spectrogram
        specData.section2 = plotSpectrogramPanel( ...
            axSpec2, audio2, Fs, time2(1), noiseFloorDb, ...
            window, overlapLength, nfft, ...
            sprintf("Spectrogram: %.2f s to %.2f s", t2Start, t2End));

        specData.compareMode = true;
        specData.section1.time = time1;
        specData.section1.audio = audio1;
        specData.section2.time = time2;
        specData.section2.audio = audio2;
        if ~isempty(spectrumTime)
            if spectrumTime >= t1Start && spectrumTime <= t1End
                section = specData.section1;
            elseif spectrumTime >= t2Start && spectrumTime <= t2End
                section = specData.section2;
            else
                error("Requested spectrum time must fall in a selected section.");
            end
            specData.pointSpectrum = getSpectrumAtTime(section,spectrumTime);
        end

    else
        % Full-file mode
        time = (0:length(audio)-1) / Fs;
        if ~isempty(t1Start)
            [audio,time] = extractAudioSegment(audio,Fs,max(0,t1Start),min(totalDuration,t1End));
        end

        axSpec = [];
        if showPlots
            tiledlayout(2, 1);

            axWave = nexttile;
            plot(axWave, time, audio);
            xlabel(axWave, "Time [s]");
            ylabel(axWave, "Amplitude");
            title(axWave, "Audio Waveform");
            grid(axWave, "on");

            axSpec = nexttile;
        end
        oneSpec = plotSpectrogramPanel( ...
            axSpec, audio, Fs, time(1), noiseFloorDb, ...
            window, overlapLength, nfft, ...
            sprintf("Spectrogram, noise floor = %.1f dB", noiseFloorDb));

        specData.compareMode = false;
        specData.audio = audio;
        specData.time = time;
        specData.S = oneSpec.S;
        specData.F = oneSpec.F;
        specData.T = oneSpec.T;
        specData.P = oneSpec.P;
        specData.PdB = oneSpec.PdB;
        specData.PdB_floored = oneSpec.PdB_floored;
        specData.peakFrequency = oneSpec.peakFrequency;

        if ~isempty(spectrumTime)
            specData.pointSpectrum = getSpectrumAtTime(oneSpec, spectrumTime);
        end

    end

    specData.Fs = Fs;
    specData.noiseFloorDb = noiseFloorDb;
    specData.fileName = fileName;

    if showPlots
        datacursormode(fig, "off");
        disp("Click on a spectrogram to inspect time, frequency, and power.");
    end


    function [segmentAudio, segmentTime] = extractAudioSegment(audioIn, FsIn, startTime, endTime)
        startIndex = floor(startTime * FsIn) + 1;
        endIndex = min(length(audioIn), ceil(endTime * FsIn));
        if endTime <= startTime || endIndex-startIndex+1 < 8
            error("Select a time range containing at least eight audio samples.");
        end

        segmentAudio = audioIn(startIndex:endIndex);
        segmentTime = ((startIndex:endIndex)-1) / FsIn;
    end


    function specOut = plotSpectrogramPanel(axSpec, audioIn, FsIn, timeOffset, noiseFloor, windowIn, overlapIn, nfftIn, titleText)

        if numel(audioIn) < length(windowIn)
            windowIn = hann(numel(audioIn),"periodic");
            overlapIn = floor(0.75*numel(audioIn));
        end
        [S, F, Tlocal, P] = spectrogram(audioIn, windowIn, overlapIn, nfftIn, FsIn);

        % Convert local segment time to original MP3 time
        T = Tlocal + timeOffset;

        % Relative dB, loudest point is 0 dB
        PdB = pow2db(max(P / max(max(P(:)),realmin),realmin));
        PdB_floored = max(PdB,noiseFloor);

        [~, maxIndex] = max(P, [], 1);
        peakFrequency = F(maxIndex);
        specOut = struct('S',S,'F',F,'T',T,'P',P,'PdB',PdB, ...
            'PdB_floored',PdB_floored,'peakFrequency',peakFrequency);
        if isempty(axSpec), return; end

        hImg = imagesc(axSpec, T, F, PdB_floored);
        axis(axSpec, "xy");

        xlabel(axSpec, "Original Time [s]");
        ylabel(axSpec, "Frequency [Hz]");
        title(axSpec, titleText);

        colormap(axSpec, turbo);
        c = colorbar(axSpec);
        ylabel(c, "Relative Power [dB]");

        ylim(axSpec, [0, min(20000, FsIn/2)]);
        clim(axSpec, [noiseFloor, 0]);

        hold(axSpec, "on");

        hPeak = plot(axSpec, T, peakFrequency, "w", ...
            "LineWidth", 1.2, ...
            "HitTest", "off");

        legend(axSpec, hPeak, "Peak Frequency");

        % Crosshair lines
        hVerticalLine = plot(axSpec, [NaN NaN], [NaN NaN], "w--", ...
            "LineWidth", 1.1, ...
            "HitTest", "off");

        hHorizontalLine = plot(axSpec, [NaN NaN], [NaN NaN], "w--", ...
            "LineWidth", 1.1, ...
            "HitTest", "off");

        % Selected point marker
        hMarker = plot(axSpec, NaN, NaN, "wo", ...
            "MarkerFaceColor", "w", ...
            "MarkerSize", 7, ...
            "HitTest", "off");

        % Text box
        hText = text(axSpec, 0.01, 0.95, "", ...
            "Units", "normalized", ...
            "Color", "w", ...
            "FontWeight", "bold", ...
            "BackgroundColor", "k", ...
            "Margin", 5, ...
            "HitTest", "off");

        set(hImg, "ButtonDownFcn", ...
            @(src, event) updateSpectrogramCursor(axSpec, hMarker, hVerticalLine, ...
            hHorizontalLine, hText, T, F, PdB, PdB_floored));

        set(hImg, "HitTest", "on");
        set(hImg, "PickableParts", "all");

    end


    function updateSpectrogramCursor(axSpec, hMarker, hVerticalLine, hHorizontalLine, hText, T, F, PdB, PdB_floored)

        point = axSpec.CurrentPoint;

        clickedTime = point(1, 1);
        clickedFreq = point(1, 2);

        xLimits = xlim(axSpec);
        yLimits = ylim(axSpec);

        if clickedTime < xLimits(1) || clickedTime > xLimits(2) || ...
           clickedFreq < yLimits(1) || clickedFreq > yLimits(2)
            return;
        end

        [~, tIndex] = min(abs(T - clickedTime));
        [~, fIndex] = min(abs(F - clickedFreq));

        nearestTime = T(tIndex);
        nearestFreq = F(fIndex);
        truePower = PdB(fIndex, tIndex);
        shownPower = PdB_floored(fIndex, tIndex);

        set(hMarker, ...
            "XData", nearestTime, ...
            "YData", nearestFreq);

        set(hVerticalLine, ...
            "XData", [nearestTime nearestTime], ...
            "YData", yLimits);

        set(hHorizontalLine, ...
            "XData", xLimits, ...
            "YData", [nearestFreq nearestFreq]);

        infoText = {
            sprintf('Time: %.4f s', nearestTime)
            sprintf('Frequency: %.2f Hz', nearestFreq)
            sprintf('True Power: %.2f dB', truePower)
            sprintf('Shown Power: %.2f dB', shownPower)
        };

        set(hText, "String", infoText);

        fprintf("\nSpectrogram point:\n");
        fprintf("Time: %.4f s\n", nearestTime);
        fprintf("Frequency: %.2f Hz\n", nearestFreq);
        fprintf("True Power: %.2f dB\n", truePower);
        fprintf("Shown Power: %.2f dB\n", shownPower);
    end

    function pointSpectrum = getSpectrumAtTime(specIn, requestedTime)
        % Gets the frequency and amplitude arrays at the spectrogram slice
        % closest to requestedTime.

        T = specIn.T;
        F = specIn.F;
        S = specIn.S;
        P = specIn.P;

        % Find nearest spectrogram time slice
        [~, timeIndex] = min(abs(T - requestedTime));

        actualTime = T(timeIndex);

        % Frequency array
        frequencies = F;

        % Amplitude/magnitude spectrum from complex STFT values
        amplitudes = abs(S(:, timeIndex));

        % Normalize amplitude so the largest value at this time is 1
        normalizedAmplitudes = amplitudes ./ max(amplitudes + eps);

        % Power spectrum
        power = P(:, timeIndex);

        % Relative dB power, where the loudest frequency at this time is 0 dB
        powerDb = 10 * log10(power ./ max(power + eps) + eps);

        pointSpectrum.requestedTime = requestedTime;
        pointSpectrum.actualTime = actualTime;
        pointSpectrum.timeIndex = timeIndex;

        pointSpectrum.frequencies = frequencies;
        pointSpectrum.amplitudes = amplitudes;
        pointSpectrum.normalizedAmplitudes = normalizedAmplitudes;
        pointSpectrum.power = power;
        pointSpectrum.powerDb = powerDb;
    end
end
