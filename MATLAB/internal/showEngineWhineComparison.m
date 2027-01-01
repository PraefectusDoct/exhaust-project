function fig=showEngineWhineComparison(report,onApply,stopOtherAudio)
%SHOWENGINEWHINECOMPARISON Listen at matched RMS and inspect the matched pull.
fig=uifigure('Name','Matched whine comparison','Tag','EngineWhineComparison', ...
    'Position',[170 100 1050 680]);
grid=uigridlayout(fig,[5 1],'RowHeight',{66,62,'1x','1x',34});
description=sprintf(['First Challenger pull against its reconstructed whine, using the same estimated RPM and shifts. ' ...
    'Lower comparison error is better (%.2f to %.2f). Selected model uses %d stable tracks and %d recovered fragments.\n' ...
    'Second clip and gentle simulation are an unfitted listening check. Their RPM and timing are approximate.'], ...
    report.baselineScore,report.bestScore,report.whineOrders.stableTracks,report.whineOrders.recoveredTracks);
uilabel(grid,'Text',description,'WordWrap','on');
a=report.baselineTerms;b=report.bestTerms;
detail=sprintf(['%d trials · Peak error %.2f → %.2f semitones · Mix shape %.2f → %.2f dB · High/low balance error %.2f → %.2f dB\n' ...
    'Second clip (excluded from fit) · mean band error %.2f → %.2f dB. Gear and RPM are uncertain.'], ...
    numel(report.trialScores),a.pitch,b.pitch,a.original,b.original,a.balance,b.balance,report.transferDB);
uilabel(grid,'Text',detail,'WordWrap','on');
labels={'Reconstructed whine','Baseline whine','Refined whine'};
features={report.targetFeatures,report.baselineFeatures,report.bestFeatures};
upper=uiaxes(grid);
lower=uiaxes(grid);
hold(upper,'on');hold(lower,'on');
for k=1:numel(features)
    item=features{k};
    plot(upper,item.time,item.levelDB,'LineWidth',1.2,'DisplayName',labels{k});
    ridge=item.ridgeHz;
    ridge(report.targetFeatures.frameWeight<.015)=NaN;
    plot(lower,item.time,ridge/1000,'.','DisplayName',labels{k});
end
orders=report.whineOrders.referenceHz;
for k=1:min(3,numel(orders))
    expected=orders(k)*report.timeline.rpm/report.referenceRPM;
    plot(lower,report.timeline.time,expected/1000,':','Color',[.55 .55 .55], ...
        'HandleVisibility','off');
end
shifts=report.timeline.options.referenceShiftTimes;
for time=reshape(shifts,1,[])
    xline(upper,time,':','HandleVisibility','off');
    xline(lower,time,':','HandleVisibility','off');
end
linkaxes([upper lower],'x');xlim(lower,[0 report.timeline.time(end)]);
ylabel(upper,'Whine level (relative dB)');ylim(upper,[-50 20]);
ylabel(lower,'Frequency (kHz)');xlabel(lower,'First-pull time (s)');
title(lower,'Dominant peaks and up to three supported order traces');
legend(upper,'Location','best');
controls=uigridlayout(grid,[1 4],'ColumnWidth',{'1x',72,72,190},'Padding',[0 0 0 0]);
captions=[labels {'First clip · original','First clip · baseline mix','First clip · fitted mix', ...
    'Second clip · real recording','Gentle pull · baseline','Gentle pull · fitted'}];
select=uidropdown(controls,'Items',captions,'ItemsData',1:numel(captions), ...
    'Tag','MatchedWhineAudition','Tooltip','Pick a first-pull whine or a separate gentle-pull listening check.');
uibutton(controls,'Text','Play','ButtonPushedFcn',@playSelection);
uibutton(controls,'Text','Stop','ButtonPushedFcn',@stopPlayer);
uibutton(controls,'Text','Use fit for this recording','Tag','ApplyMatchedWhineFit', ...
    'ButtonPushedFcn',@applyFit,'Tooltip','Apply the whine settings when simulating the matching first-pull reconstruction.');
whineClips=matchLevel({report.reference,report.baseline,report.refined});
mixClips=matchLevel({report.originalMix,report.baselineMix,report.bestMix});
gentleClips=matchLevel({report.secondClip,report.gentleBefore,report.gentleDemo});
clips=[whineClips mixClips gentleClips];
rates=[repmat(report.Fs,1,6) report.secondRate report.Fs report.Fs];
player=[];
fig.CloseRequestFcn=@closeReport;
styleEngineButtons(fig);

    function playSelection(varargin)
        stopOtherAudio();stopPlayer();
        player=audioplayer(clips{select.Value},rates(select.Value));
        play(player);
    end

    function stopPlayer(varargin)
        if ~isempty(player),stop(player);player=[];end
    end

    function applyFit(varargin)
        stopPlayer();
        if ~onApply()
            uialert(fig,'Select 0–3.2 seconds of sounds.mp3 with the same candidate settings to use this fit.', ...
                'Matching reconstruction required','Icon','info');
        end
    end

    function closeReport(varargin)
        stopPlayer();
        delete(fig);
    end
end

function clips=matchLevel(clips)
for k=1:numel(clips)
    clips{k}=clips{k}/max(rms(clips{k}),eps);
end
peak=max(cellfun(@(audio)max(abs(audio)),clips));
gain=.6/max(peak,eps);
clips=cellfun(@(audio)gain*audio,clips,'UniformOutput',false);
end
