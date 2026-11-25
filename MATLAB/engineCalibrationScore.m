function [score,terms] = engineCalibrationScore(reference,candidate)
%ENGINECALIBRATIONSCORE Lower is better; absolute clock alignment is preserved.
    terms=struct;
    terms.spectralShape=mean(((reference.shapeDB(:)-candidate.shapeDB(:))/12).^2);
    terms.meanSpectrum=mean(((reference.meanSpectrumDB(:)-candidate.meanSpectrumDB(:))/9).^2);
    delta=(reference.ridgeLog2Hz-candidate.ridgeLog2Hz)/.25;
    terms.toneTrajectories=mean(min(delta(:).^2,16));
    delta=(reference.logBandEnvelopeDB-candidate.logBandEnvelopeDB)/9;
    terms.temporalEnvelope=mean(delta(:).^2);
    delta=(reference.modulation-candidate.modulation)/2;
    terms.modulation=mean(delta(:).^2);
    delta=(reference.transient-candidate.transient)/1.5;
    terms.shiftTiming=mean(delta(:).^2);
    weights=[.25 .10 .25 .20 .10 .10];
    values=cell2mat(struct2cell(terms));
    score=sum(weights(:).*values(:));
end
