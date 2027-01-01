function report=test_refinements(fitReport,comparison)
%TEST_REFINEMENTS Exercise fitting, source evidence and throttle transients.
% test_refinements computes its own first-clip fit and reference comparisons.
% Supply existing reports to verify an already-computed run without refitting.
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'internal'));
folder=engineAudioFolder();
if nargin<2,comparison=compareEngineReferences(folder);end
if nargin<1,fitReport=calibrateEngineReference(comparison.results{1},fullfile(folder,'sounds.mp3'));end
assert(fitReport.bestScore<=fitReport.baselineScore);
assert(all(diff(fitReport.history.bestSoFar)<=0));
assert(isequal(fitReport.calibratedBounds,[0 3.2]));
assert(comparison.rows.WhinePowerShare(3)<comparison.rows.WhinePowerShare(1));
for k=1:numel(comparison.results)
    fit=comparison.results{k};
    sumAudio=fit.components.engine+fit.components.whine+fit.components.unassigned;
    assert(norm(sumAudio-fit.reconstruction)<1e-8);
    assert(all(fit.model.residualWhineWeights>=0 & ...
        fit.model.residualWhineWeights<=fit.componentGrouping.residualWhineMax+eps));
end
fit=fitReport.fittedResult;
timeline=simulateEngine('Challenger reference',fitReport.simulationOptions);
options=fitReport.settings;
[mix,~,diagnostics]=renderEngineSimulation(fit,timeline,options);
assert(diagnostics.evolution.used && all(isfinite(mix)) && max(abs(mix))<=1);
stems=zeros(size(mix));
for component=["engine","whine","unassigned"]
    options.component=component;
    stem=renderEngineSimulation(fit,timeline,options);stems=stems+stem;
end
assert(norm(stems-mix)<1e-8);
% Identical RPM with different pedal rates isolates the proposed transient.
time=(0:.01:3)';
quick=struct('time',time,'rpm',4500+zeros(size(time)),'gear',ones(size(time)), ...
    'shiftGain',ones(size(time)),'throttle',min(1,time/.08));
slow=quick;slow.throttle=min(1,time/1.2);
options=struct('spectralEvolution',0,'transientWhineStrength',1);
[~,~,fastDiag]=renderEngineSimulation(fit,quick,options);
[~,~,slowDiag]=renderEngineSimulation(fit,slow,options);
assert(max(fastDiag.whineLevel)>max(slowDiag.whineLevel));
assert(abs(fastDiag.whineLevel(end)-slowDiag.whineLevel(end))<.02);
self=engineCalibrationFeatures(mix,fit.Fs,3.2);
assert(engineCalibrationScore(self,self)==0);
% Verify 0.5x triad-supported companion recovery preserves engine stem, closure, and NA selectivity.
ch=comparison.results{1};
assert(norm(ch.components.engine+ch.components.whine+ch.components.unassigned-ch.reconstruction)<1e-8);
assert(comparison.rows.WhinePowerShare(1)>.055 && comparison.rows.WhinePowerShare(3)<.002);
if size(comparison.rows,1)>=4
    assert(comparison.rows.WhinePowerShare(4)<.02);
end
report=struct('fit',fitReport,'comparison',comparison,'passed',true);
fprintf('Refinement checks passed: bounded improvement, RT negative comparison, stem sums, dynamic rendering and transient response.\n');
end
