function api = engineComponentsTab(parent,getResult,reclassify,stopOthers,compareReferences)
% Candidate groups use editable frequency guides, never physical source labels.
    if nargin<5,compareReferences=[];end
    layout = uigridlayout(parent,[2 3],'ColumnWidth',{'3x','3.5x','3.5x'},'RowHeight',{'1x',60});
    settings = uigridlayout(layout,[15 2],'RowHeight', ...
        {36,26,28,26,28,26,28,32,64,160,28,32,32,44,500});
    settings.Layout.Row=1;settings.Layout.Column=1;settings.Scrollable='on';
    label = uilabel(settings,'Text','Frequency guides only — physical sources can overlap.','WordWrap','on');
    label.Layout.Column=[1 2];
    label = uilabel(settings,'Text','Engine ceiling (Hz)');label.Layout.Column=[1 2];
    engineMax = uieditfield(settings,'numeric','Value',1500,'Limits',[1 Inf],'Tag','EngineCandidateMax');
    engineMax.Layout.Column=[1 2];
    label=uilabel(settings,'Text','Whine floor (Hz)');label.Layout.Column=[1 2];
    whineMin = uieditfield(settings,'numeric','Value',2000,'Limits',[1 Inf],'Tag','WhineCandidateMin');
    whineMin.Layout.Column=[1 2];
    evidenceLabel=uilabel(settings,'Text','Whine evidence / texture share');
    evidenceLabel.Layout.Row=6;evidenceLabel.Layout.Column=[1 2];
    strictness=uieditfield(settings,'numeric','Value',.6,'Limits',[0 1],'Tag','WhineEvidenceStrictness');
    strictness.Layout.Row=7;strictness.Layout.Column=1;
    textureShare=uieditfield(settings,'numeric','Value',.3,'Limits',[0 1],'Tag','WhineTextureAllocation');
    textureShare.Layout.Row=7;textureShare.Layout.Column=2;
    update = uibutton(settings,'Text','Update candidate groups','ButtonPushedFcn',@apply);
    update.Layout.Row=8;update.Layout.Column=[1 2];
    evidenceSummary=uilabel(settings,'Text','Whine evidence awaits analysis.','WordWrap','on','Tag','WhineEvidenceSummary');
    evidenceSummary.Layout.Row=9;evidenceSummary.Layout.Column=[1 2];
    table = uitable(settings,'ColumnName',{'Hz','Amplitude','Candidate'},'RowName',[],'Tag','CandidateFrequencies');
    table.Layout.Row=10;table.Layout.Column=[1 2];
    sound = uidropdown(settings,'Items',{'Original recording','Complete reconstruction','Engine + whine','Engine candidate','Whine candidate','Unassigned'}, ...
        'ItemsData',{'reference','reconstruction','engineWhine','engine','whine','unassigned'},'Tag','CandidatePlayback');
    sound.Layout.Row=11;sound.Layout.Column=[1 2];
    playButton=uibutton(settings,'Text','Play candidate','ButtonPushedFcn',@listen);
    playButton.Layout.Row=12;playButton.Layout.Column=1;
    stopButton=uibutton(settings,'Text','Stop','ButtonPushedFcn',@stopCandidate);
    stopButton.Layout.Row=12;stopButton.Layout.Column=2;
    compareButton=uibutton(settings,'Text','Compare source separation','ButtonPushedFcn',@compareEvidence, ...
        'Tag','CompareReferenceEvidence');
    compareButton.Layout.Row=13;compareButton.Layout.Column=[1 2];
    compareButton.Enable=matlab.lang.OnOffSwitchState(~isempty(compareReferences));
    status=uilabel(settings,'Text','Reconstruct a recording to populate candidates.','WordWrap','on');
    status.Layout.Row=14;status.Layout.Column=[1 2];
    diagnosticsPanel=uipanel(settings,'BorderType','none','AutoResizeChildren','off');
    diagnosticsPanel.Layout.Row=15;diagnosticsPanel.Layout.Column=[1 2];
    diagnosticsHost=uigridlayout(diagnosticsPanel,[1 1],'Padding',[0 0 0 0]);
    referencePlots=uigridlayout(layout,[2 1],'RowSpacing',8);
    referencePlots.Layout.Row=1;referencePlots.Layout.Column=2;
    plots=uigridlayout(layout,[3 1],'RowSpacing',8);
    plots.Layout.Row=1;plots.Layout.Column=3;
    axes=gobjects(5,1);
    for i=1:5
        if i<=2,axes(i)=uiaxes(referencePlots);else,axes(i)=uiaxes(plots);end
    end
    note=uilabel(layout,'Text','Guides can be adjusted. Unassigned includes boundary-crossing tones, residual texture, and fitting differences.','WordWrap','on');
    note.Layout.Row=2;note.Layout.Column=[1 3];
    engineMax.Tooltip='Upper guide for engine candidates. This is a frequency heuristic, not a verified source separation.';
    whineMin.Tooltip='Lower guide for whine candidates. Tracks crossing guides remain unassigned.';
    update.Tooltip='Reclassify fitted tracks, update the three plots, and require a new simulation review.';
    table.Tooltip='Central model frequencies, fitted strengths, and candidate groups.';
    sound.Tooltip='Choose which candidate reconstruction to listen to.';
    strictness.Tooltip='Minimum whine evidence confidence from zero to one. Higher values require stronger tonal-family and movement evidence. Update candidate groups to apply.';
    textureShare.Tooltip='Maximum share of residual texture allocated to the whine candidate when its tonal evidence supports it. Zero leaves all texture unassigned. Update candidate groups to apply.';
    compareButton.Tooltip='Compare the same candidate classifier on Challenger 0–3.2 s, cammed idle 2–5.2 s, and the central 3.2 s of RTidle. This checks source-separation evidence; it does not fit a throttle simulation.';
    playButton.Tooltip='Play the chosen candidate group at the common reference gain.';
    stopButton.Tooltip='Stop candidate playback.';
    player=[];
    api=struct('refresh',@refresh,'close',@stopCandidate,'diagnosticsHost',diagnosticsHost,'diagnosticsPanel',diagnosticsPanel, ...
        'diagnosticsGrid',settings,'diagnosticsRow',15);
    function apply(varargin)
        try
            if engineMax.Value>=whineMin.Value,error('Engine ceiling must be below whine floor.');end
            stopCandidate();
            reclassify(engineMax.Value,whineMin.Value, ...
                struct('TrackConfidence',strictness.Value,'ResidualWhineMax',textureShare.Value));
        catch err
            status.Text=err.message;
        end
    end
    function refresh(varargin)
        data=getResult();
        if isempty(data),return;end
        if isfield(data,'candidateGuides')
            engineMax.Value=data.candidateGuides(1);
            whineMin.Value=data.candidateGuides(2);
        end
        if isfield(data,'componentGrouping')
            strictness.Value=data.componentGrouping.trackConfidence;
            textureShare.Value=data.componentGrouping.residualWhineMax;
        end
        labels=string(data.model.toneGroups);
        table.Data=[num2cell(data.model.tones{:,1:2}),cellstr(labels)];
        names=["reference","reconstruction","engine","whine","unassigned"];
        captions=["Original excerpt","Complete reconstruction","Engine candidate","Whine candidate","Unassigned"];
        n=min(2048,numel(data.reference));w=hann(n,'periodic');
        [~,~,~,refPower]=spectrogram(data.reference,w,floor(.75*n),4096,data.Fs);
        peak=max(max(refPower(:)),realmin);
        offset=0;
        if isfield(data,'sourceStartSeconds'),offset=data.sourceStartSeconds;end
        for j=1:5
            if j<=2, audio=data.(names(j)); else, audio=data.components.(names(j)); end
            [~,f,t,p]=spectrogram(audio,w,floor(.75*n),4096,data.Fs);
            imagesc(axes(j),t+offset,f,pow2db(max(p/peak,realmin)),[-80 0]);
            axes(j).YDir='normal';ylim(axes(j),[0 min(20000,data.Fs/2)]);
            title(axes(j),captions(j));ylabel(axes(j),'Hz');
            if any(j==[2 5]),xlabel(axes(j),'Source time (s)');else,axes(j).XTickLabel=[];end
        end
        linkaxes(axes,'xy');
        xlim(axes(1),offset+[0 numel(data.reference)/data.Fs]);
        ylim(axes(1),[0 min(20000,data.Fs/2)]);
        status.Text=sprintf('%d central tones. Candidate groups sum to the reconstruction.',height(data.model.tones));
        if isfield(data,'componentEvidence')
            evidence=data.componentEvidence;
            if evidence.hasConvincingWhine
                evidenceSummary.Text=sprintf('Whine evidence score %.0f/100\n%d supported tracks; %.2f%% residual texture assigned', ...
                    100*evidence.maxConfidence,evidence.familyCounts,100*evidence.residualFraction);
            else
                evidenceSummary.Text=sprintf('No convincing whine evidence\nStrongest candidate score %.0f/100',100*evidence.maxConfidence);
            end
            evidenceSummary.Tooltip=char(evidence.note);
        end
    end
    function compareEvidence(varargin)
        if isempty(compareReferences),return;end
        compareButton.Enable='off';
        status.Text='Comparing idle and first-clip evidence...';
        compareReferences(@comparisonReady,@comparisonFailed);
    end
    function comparisonReady(report)
        compareButton.Enable='on';
        note.Text=char(report.summary);
        note.Tooltip=char(report.summary);
        status.Text='Reference evidence comparison complete.';
    end
    function comparisonFailed(err)
        compareButton.Enable='on';
        if strcmp(err.identifier,'EngineTaskView:Cancelled')
            status.Text=err.message;
        else
            status.Text=['Evidence comparison failed: ' err.message];
        end
    end
    function listen(varargin)
        try
            stopOthers();stopCandidate();data=getResult();
            if isempty(data)
                status.Text='Recording analysis is still running.';
                return
            end
            combined=data.components.engine+data.components.whine;
            if string(sound.Value)=="engineWhine"
                x=combined;
            elseif any(string(sound.Value)==["reference","reconstruction"])
                x=data.(string(sound.Value));
            else
                x=data.components.(string(sound.Value));
            end
            gain=.25/max(max(abs([data.reference;data.reconstruction;combined])),eps);
            player=audioplayer(gain*x,data.Fs);
            player.TimerPeriod=.08;
            spectrum=getappdata(ancestor(parent,'figure'),'EngineLiveSpectrum');
            if ~isempty(spectrum),spectrum.attach(player,gain*x,data.Fs,['Candidate: ' char(sound.Value)]);end
            play(player);
        catch err
            status.Text=err.message;
        end
    end
    function stopCandidate(varargin)
        if ~isempty(player),stop(player);end
    end
end
