function sections=engineCalibrationSections(reference,candidate)
%ENGINECALIBRATIONSECTIONS Fixed-clock first-clip differences in short sections.
% Band levels are signed candidate-minus-reference after global RMS matching.
edges=unique([0:.4:reference.duration reference.duration]);
values=zeros(numel(edges)-1,7);
delta=candidate.logBandEnvelopeDB-reference.logBandEnvelopeDB;
low=reference.bandsHz(:,2)<=1500;
whine=reference.bandsHz(:,1)>=1500 & reference.bandsHz(:,2)<=9000;
high=reference.bandsHz(:,1)>=9000;
for k=1:numel(edges)-1
    chosen=reference.time>=edges(k) & reference.time<edges(k+1);
    shape=candidate.shapeDB(:,chosen,:)-reference.shapeDB(:,chosen,:);
    ridge=12*(candidate.ridgeLog2Hz(:,chosen)-reference.ridgeLog2Hz(:,chosen));
    values(k,:)=[edges(k) edges(k+1) mean(delta(low,chosen),'all') ...
        mean(delta(whine,chosen),'all') mean(delta(high,chosen),'all') ...
        mean(abs(shape),'all') mean(abs(ridge),'all')];
end
sections=array2table(values,'VariableNames',{'Start_s','End_s','LowLevelDelta_dB', ...
    'WhineRangeLevelDelta_dB','HighLevelDelta_dB','ShapeError_dB','RidgeError_semitones'});
end
