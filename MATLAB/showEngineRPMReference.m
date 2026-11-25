function fig=showEngineRPMReference(result)
%SHOWENGINERPMREFERENCE Explain source anchors separately from simulated RPM.
tag='EngineRPMReferenceDetails';fig=findall(groot,'Type','figure','Tag',tag);
if isempty(fig),fig=uifigure('Name','Recording RPM reference details','Tag',tag,'Position',[200 140 1050 650]);
else,delete(fig.Children);figure(fig);end
grid=uigridlayout(fig,[4 1],'RowHeight',{145,140,55,'1x'});
note="Uncalibrated source.";
if ~isempty(result) && isfield(result,'sourceReference'),note=result.sourceReference.note;end
uilabel(grid,'Text',sprintf(['%s\n\nSource RPM calibrates recorded frequencies; Starting RPM and Idle RPM describe the simulation. ' ...
    'Use recording RPM anchors applies known references. Editing Source RPM anchor switches to a manual middle-of-selection assumption. ' ...
    'Changing a mathematical reference alone must not transpose an explicitly calibrated source trajectory.'],note),'WordWrap','on');
sources=["Cammed idle.mp3";"RTidle.wav";"sounds.mp3 first clip";"sounds.mp3 second clip"];
anchors=["~800 RPM, established idle";"~1500 RPM at settled tail after startup"; ...
    "~1500 RPM initially, first gear, four approximate shifts";"60 to 80–90 mph, no audible shifts; gear/RPM unknown"];
uitable(grid,'Data',table(sources,anchors),'ColumnName',{'Recording','User reference'},'RowName',[]);
uilabel(grid,'Text',['Speed hypotheses below assume stock 8HP90 ratios, 2.62 axle, 305/35ZR20 tire at the listed 731 rev/mile, locked converter and no slip. ' ...
    'They are not a gear determination or a calibrated RPM trajectory. Tire/axle changes and converter slip alter them.'],'WordWrap','on');
hypotheses=engineRoadRPMHypotheses();
cells=[num2cell(hypotheses.Gear) num2cell(hypotheses.Ratio) ...
    cellstr(compose('%.0f',hypotheses.RPM_at_60mph)) ...
    cellstr(compose('%.0f',hypotheses.RPM_at_80mph)) ...
    cellstr(compose('%.0f',hypotheses.RPM_at_90mph))];
uitable(grid,'Data',cells,'ColumnName',{'Gear','Ratio','RPM at 60 mph','RPM at 80 mph','RPM at 90 mph'},'RowName',[]);
end
