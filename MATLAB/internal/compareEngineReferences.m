function report=compareEngineReferences(audioFolder,guides,options)
%COMPAREENGINEREFERENCES Same-settings diagnostics, never a classifier label.
% First Challenger interval only; the second driving clip is not evaluated.
if nargin<2,guides=[1500 2000];end
if nargin<3,options=struct;end
audioFolder=string(audioFolder);
names=["Challenger acceleration","Cammed Hellcat idle (~800 RPM)","R/T startup / settled fast idle (~1500 RPM)"];
files=[fullfile(audioFolder,'sounds.mp3'), ...
    fullfile(audioFolder,'idle.mp3'),fullfile(audioFolder,'RTidle.wav')];
extras=["scatpackPull.mp3","SuperchargerNoises.mp3"];
descriptions=["Scat Pack pull","Additional whine recording"];
extraFiles=fullfile(audioFolder,extras);
available=isfile(extraFiles);
files=[files extraFiles(available)];names=[names descriptions(available)];
count=numel(files);
fits=cell(count,1);bounds=zeros(count,2);powerShare=zeros(count,3);confidence=zeros(count,1);
textureFraction=zeros(count,1);families=zeros(count,1);
for k=1:count
    if isfield(options,'progressFcn')
        options.progressFcn("Comparing "+names(k)+"...",(k-1)/count);
    end
    info=audioinfo(files(k));duration=min(3.2,info.Duration);
    if k==1,first=0;elseif k==2,first=min(2,info.Duration-duration);else,first=(info.Duration-duration)/2;end
    bounds(k,:)=[first first+duration];
    fit=runEnginePreview(files(k),bounds(k,:),48,-55,[30 min(20000,.49*info.SampleRate)], ...
        [0 1 1;duration 1 1],65,struct('LowBandTones',48,'HighBandTones',64, ...
        'ResidualPasses',2,'NoiseMix',.25,'HighNoiseMix',.6));
    if ~isequal(guides,fit.candidateGuides) || ...
            any(isfield(options,{'TrackCoverage','TrackConfidence','ResidualWhineMax'}))
        fit=candidateComponents(fit,guides(1),guides(2),options);
    end
    fits{k}=fit;
    for g=1:3
        groups=["engine","whine","unassigned"];
        powerShare(k,g)=sum(fit.components.(groups(g)).^2);
    end
    powerShare(k,:)=powerShare(k,:)/max(sum(powerShare(k,:)),eps);
    confidence(k)=fit.componentEvidence.maxConfidence;
    families(k)=fit.componentEvidence.familyCounts;
    textureFraction(k)=fit.componentEvidence.residualFraction;
end
rows=table(names',bounds(:,1),bounds(:,2),powerShare(:,1),powerShare(:,2),powerShare(:,3), ...
    confidence,families,textureFraction,'VariableNames',{'Source','StartSeconds','EndSeconds', ...
    'EnginePowerShare','WhinePowerShare','UnassignedPowerShare','MaxWhineConfidence', ...
    'SupportedTracks','ResidualWhineFraction'});
summary=char("Whine candidate power share · "+strjoin(names+" "+compose("%.2f%%",100*powerShare(:,2)')," | ")+ ...
    ". Operating conditions differ. These estimates do not identify a supercharger.");
report=struct('summary',summary,'rows',rows,'results',{fits},'guides',guides, ...
    'note',"The second sounds.mp3 clip is excluded. No source labels are supplied to the classifier.");
if isfield(options,'progressFcn'),options.progressFcn('Reference comparison ready',1);end
end
