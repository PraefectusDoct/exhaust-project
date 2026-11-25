function fig=showEngineCalibrationReport(report,onApply)
%SHOWENGINECALIBRATIONREPORT Inspect numerical fit errors without changing audio.
if nargin<2,onApply=[];end
tag='EngineFirstClipDiagnostics';fig=findall(groot,'Type','figure','Tag',tag);
if isempty(fig),fig=uifigure('Name','First-clip fit diagnostics','Tag',tag,'Position',[160 120 1150 650]);
else,delete(fig.Children);figure(fig);end
grid=uigridlayout(fig,[4 1],'RowHeight',{65,230,'1x',30});
uilabel(grid,'Text',sprintf(['First clip only; target is its reconstruction. Global RMS matched. ' ...
    'Positive band delta means simulation is louder in that band. Frequency bands are not physical components.\n' ...
    'Fit error %.3f to %.3f; estimated RPM/shift timing, not measured telemetry.'],report.baselineScore,report.bestScore), ...
    'WordWrap','on');
sections=engineCalibrationSections(report.referenceFeatures,report.bestFeatures);
if isfield(report,'baselineFeatures')
    before=engineCalibrationSections(report.referenceFeatures,report.baselineFeatures);
    sections.BeforeShapeError_dB=before.ShapeError_dB;
end
labels={'Start (s)','End (s)','Low delta (dB)','Whine-range delta (dB)', ...
    'High delta (dB)','Shape error (dB)','Ridge error (semitones)'};
if isfield(report,'baselineFeatures'),labels{end+1}='Before shape error (dB)';end
uitable(grid,'Data',sections,'ColumnName',labels,'RowName',[],'Tag','FirstClipSectionErrors');
ax=uiaxes(grid);features=report.bestFeatures;reference=report.referenceFeatures;
delta=features.logBandEnvelopeDB-reference.logBandEnvelopeDB;
bands=reference.bandsHz;
low=bands(:,2)<=1500;mid=bands(:,1)>=1500 & bands(:,2)<=9000;high=bands(:,1)>=9000;
plot(ax,features.time,mean(delta(low,:),1),features.time,mean(delta(mid,:),1), ...
    features.time,mean(delta(high,:),1));yline(ax,0,':');
xlabel(ax,'First-clip time (s)');ylabel(ax,'Simulated minus reference (dB)');
legend(ax,{'35–1500 Hz','1500–9000 Hz','9000–15800 Hz'},'Location','best');
title(ax,'Band balance through acceleration and gear changes');
if ~isempty(onApply)
    uibutton(grid,'Text','Use fitted Challenger reference in simulator', ...
        'ButtonPushedFcn',@(varargin)onApply(),'Tag','ApplyReferenceFit');
end
styleEngineButtons(fig);
end
