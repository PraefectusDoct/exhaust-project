function ref=refineEngineRPM(result)
% Retain explicit reference anchors and allow manual calibration to override.
ref=engineSourceReference(result.sourcePath,result.sourceBounds);
e=estimateEngineRPM(result.reference,result.Fs,ref);
ref.estimate=e;
if isempty(e.time),return;end
if (ref.known && isempty(ref.sourceRPMTime)) || ref.crossesEdit
    ref.estimate.used=false;
end
if ref.estimate.used
    if isempty(ref.sourceRPMTime)
        ref.sourceRPMTime=[0;e.time;diff(result.sourceBounds)];
        ref.sourceRPMValues=e.rpm([1 1:end end]);
        ref.note="Estimated from V8 harmonics. Check for octave errors.";
        ref.known=true;
    else
        delta=interp1(e.time,e.rpm-e.prior,ref.sourceRPMTime,'linear',0);
        ref.sourceRPMValues=ref.sourceRPMValues+delta;
        ref.note="Audio-corrected RPM where harmonics agree. Other sections use the estimated shift curve.";
    end
    ref.referenceRPM=interp1(ref.sourceRPMTime,ref.sourceRPMValues,mean(ref.sourceRPMTime([1 end])));
end
ref.note=ref.note+sprintf(' Mean harmonic confidence %.0f%%.',100*mean(e.confidence));
end
