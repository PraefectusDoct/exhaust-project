function [whine,weights] = candidateWhineResidual(residual,fs,tracks,selected,confidence,maximum,model)
%CANDIDATEWHINERESIDUAL Allocate bounded texture following supported tracks.
whine = zeros(size(residual));
weights = zeros(0,1);
if isfield(model,'noiseFrequencies'), weights = zeros(size(model.noiseFrequencies)); end
if ~any(selected) || maximum<=0 || numel(residual)<64, return; end
% Fixed analysis parameters require padding for exact STFT/ISTFT length.
windowLength = min(1024,2^floor(log2(numel(residual))));
hop = windowLength/4;
overlap = windowLength-hop;
prefix = windowLength;
padded = [zeros(prefix,1);residual(:);zeros(windowLength,1)];
extra = mod(-(numel(padded)-overlap),hop);
padded = [padded;zeros(extra,1)];
window = sqrt(hann(windowLength,'periodic'));
[spectrum,frequency,time] = stft(padded,fs,'Window',window, ...
    'OverlapLength',overlap,'FFTLength',windowLength,'FrequencyRange','onesided');
time = time(:)-prefix/fs;
frequency = frequency(:);
mask = zeros(size(spectrum));
for k = find(selected(:))'
    track = tracks{k};
    center = interp1(track.time,track.hz,time,'linear',NaN);
    amplitude = interp1(track.time,track.amplitude,time,'linear',0);
    amplitude = amplitude/max(max(amplitude),eps);
    width = max(180,.12*center);
    distance = abs(frequency-center')./width';
    local = max(0,1-distance).^2;
    local(~isfinite(local)) = 0;
    % Nearby residual energy must share the fitted family's load envelope.
    energy = sum(abs(spectrum).^2.*local,1)';
    active = isfinite(center) & amplitude>0;
    agreement = 0;
    if nnz(active)>=6
        a = amplitude(active); b = sqrt(energy(active));
        a = a-mean(a); b = b-mean(b);
        agreement = dot(a,b)/max(norm(a)*norm(b),eps);
    end
    if agreement<-.25, continue; end
    % Frequency-following family support is already evidence. Regenerated
    % random texture need not reproduce the original amplitude correlation;
    % use envelope agreement to adjust that evidence rather than veto it.
    envelopeSupport = .35+.65*min(1,max(0,agreement));
    local = local.*(maximum*confidence(k)*envelopeSupport*sqrt(amplitude)');
    mask = max(mask,local);
end
masked = spectrum.*mask;
restored = istft(masked,fs,'Window',window,'OverlapLength',overlap, ...
    'FFTLength',windowLength,'FrequencyRange','onesided','ConjugateSymmetric',true);
restored = real(restored(:));
if numel(restored)<prefix+numel(residual)
    error('Residual ISTFT did not preserve the padded signal length.');
end
whine = restored(prefix+(1:numel(residual)));
if ~isempty(weights)
    power = abs(spectrum).^2;
    effective = sum(mask.*power,2)./max(sum(power,2),eps);
    weights = interp1(frequency,effective,model.noiseFrequencies,'linear',0);
    weights = min(maximum,max(0,weights));
end
end
