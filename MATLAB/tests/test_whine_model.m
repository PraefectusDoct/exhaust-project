function report=test_whine_model(fit)
%TEST_WHINE_MODEL Check confidence, audition, optimization and cache behavior.
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'internal'));
fs=44100;t=(0:2*fs-1)'/fs;
rpm=2100+1100*t;
x=sum(cos(2*pi*cumtrapz(t,rpm/60)*[4 8 12 16]),2);
ref=engineSourceReference('unlabeled',[0 2]);
e=estimateEngineRPM(x,fs,ref);
assert(e.used && median(abs(e.rpm-2100-1100*e.time))<40);
quiet=estimateEngineRPM(zeros(size(t)),fs,ref);
assert(~quiet.used && ~any(quiet.confidence));
single=estimateEngineRPM(cos(2*pi*260*t),fs,ref);
assert(~single.used);
ref.sourceRPMTime=[0;2];ref.sourceRPMValues=[800;800];
idle=estimateEngineRPM(x,fs,ref);
assert(~idle.used && all(idle.rpm==800));
opts=struct('dynamicWhine',true,'whinePedalExponent',.7,'transientWhineStrength',.35, ...
    'whineAttack',.1,'whineRelease',.3);
t=(0:.01:3)';pedal=.1+.9*(t>=1 & t<2);
[volume,boost,bypass]=engineWhineControl(t,pedal,.65*ones(size(t)),ones(size(t)),zeros(size(t)),opts);
assert(all(boost>=0 & boost<=1) && all(bypass>=0 & bypass<=1));
assert(boost(101)<boost(120) && boost(190)>boost(205) && boost(205)>boost(end));
assert(volume(190)>volume(90) && bypass(190)<bypass(end));
if nargin==0
    fit=runEnginePreview(fullfile(engineAudioFolder(),'sounds.mp3'),[0 3.2], ...
        48,-55,[30 20000],[0 1 1;3.2 1 1],65);
end
manual=engineSourceOptions(fit,struct('useSourceCalibration',false));
assert(~isfield(manual,'sourceRPMTime'));
report=compareEngineWhine(fit);
assert(report.referenceRPM==fit.sourceReference.referenceRPM);
assert(all(isfinite(report.trialScores)) && numel(report.trialScores)>=200);
assert(report.bestScore<=report.baselineScore && report.bestTerms.original<=report.baselineTerms.original);
assert(whineMatchScore(report.targetFeatures,report.targetFeatures, ...
    report.baselineFeatures,report.baselineFeatures)==0);
assert(all(isfinite(report.transferDB)));
settings=report.settings;settings.referenceRPM=report.referenceRPM;
[a,~,~,parts]=renderEngineSimulation(fit,report.timeline,settings);
assert(norm(sum(parts,2)-report.bestMix)<1e-8);
[b,~,d]=renderEngineSimulation(fit,report.timeline,settings);
assert(d.evolution.reused && isequal(a,b));
options=settings;options.whineStrength=0;
[silent,~,d,muted]=renderEngineSimulation(fit,report.timeline,options);
assert(d.evolution.reused && norm(a-silent)>0 && ~any(muted(:,2)));
assert(isequal(parts(:,[1 3]),muted(:,[1 3])));
options=settings;options.dynamicWhine=false;
[~,~,d,classic]=renderEngineSimulation(fit,report.timeline,options);
assert(~d.evolution.reused && isequal(parts(:,1),classic(:,1)));
assert(norm(classic(:,2)-parts(:,2))>0);
drive=report.timeline;drive.rpm=drive.rpm*.98;
[c,~,d]=renderEngineSimulation(fit,drive,options);
assert(~d.evolution.reused && ~isequal(c,b));
fprintf('Whine checks passed. %d trials, %.4f to %.4f. Second clip %.3f to %.3f dB.\n', ...
    numel(report.trialScores),report.baselineScore,report.bestScore,report.transferDB);
end
