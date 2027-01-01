function output = engineResample(audio,sourceRate,targetRate)
% Resample a mono column with a delay-compensated Kaiser-windowed sinc FIR.
% Evaluate only the taps that land on input samples so this works on threads.
    if sourceRate == targetRate || isempty(audio)
        output = audio;
        return
    end

    divisor = gcd(sourceRate,targetRate);
    up = targetRate/divisor;
    down = sourceRate/divisor;
    scale = max(up,down);
    halfLength = 10*scale;
    taps = (-halfLength:halfLength)'/scale;
    kernel = sinc(taps).*kaiser(numel(taps),5);
    kernel = cast(up*kernel/sum(kernel),'like',audio);

    inputCount = numel(audio);
    outputCount = ceil(inputCount*up/down);
    output = zeros(outputCount,1,'like',audio);
    radius = ceil(halfLength/up);
    offsets = -radius:radius;
    blockSize = max(1,floor(2^18/numel(offsets)));
    for first = 1:blockSize:outputCount
        block = (first:min(first+blockSize-1,outputCount))';
        clock = (block-1)*down;
        sampleIndex = floor(clock/up)+1+offsets;
        tapIndex = mod(clock,up)-up*offsets+halfLength+1;
        valid = sampleIndex>=1 & sampleIndex<=inputCount & ...
            tapIndex>=1 & tapIndex<=numel(kernel);
        sampleIndex(~valid) = 1;
        tapIndex(~valid) = 1;
        terms = audio(sampleIndex(:)).*kernel(tapIndex(:));
        terms(~valid(:)) = 0;
        output(block) = sum(reshape(terms,numel(block),[]),2);
    end
end
