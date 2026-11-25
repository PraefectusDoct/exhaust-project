classdef EngineLiveSpectrum < handle
    %ENGINELIVESPECTRUM Shared spectrum of the samples actually being played.
    properties (Access=private)
        Axes
        Trace
        Samples = []
        Rate = 1
        Source = []
        Label = ''
        Revision = 0
        LastSample = 1
        Closed = false
    end
    methods
        function app=EngineLiveSpectrum(parent)
            grid=uigridlayout(parent,[1 1],'Padding',[4 0 4 0]);
            app.Axes=uiaxes(grid,'XScale','log','XLim',[20 20000], ...
                'YLim',[-90 0],'Tag','EngineLiveSpectrumAxes');
            app.Axes.XTick=[20 100 1000 10000];
            app.Axes.XTickLabel={'20','100','1k','10k'};
            app.Axes.YTick=[-80 -40 0];
            app.Axes.FontSize=9;
            app.Axes.Toolbar.Visible='off';disableDefaultInteractivity(app.Axes);
            app.Trace=plot(app.Axes,NaN,NaN,'LineWidth',1,'Tag','EngineLiveSpectrumTrace');
            xlabel(app.Axes,'Frequency (Hz)');ylabel(app.Axes,'Amplitude (dBFS)');
            title(app.Axes,'Live spectrum — play audio on any tab','FontSize',10);
        end

        function attach(app,player,samples,fs,label)
            if app.Closed,return;end
            app.Revision=app.Revision+1;revision=app.Revision;
            app.Samples=mean(samples,2);app.Rate=fs;app.Source=player;app.Label=char(label);
            previousTick=player.TimerFcn;previousStop=player.StopFcn;
            player.TimerFcn=@(source,event)app.tick(source,event,revision,previousTick,false);
            player.StopFcn=@(source,event)app.tick(source,event,revision,previousStop,true);
            app.update(1);
        end

        function update(app,sample)
            if app.Closed || isempty(app.Samples) || ~isgraphics(app.Axes),return;end
            last=max(1,min(numel(app.Samples),round(sample)));
            app.LastSample=last;
            width=min(numel(app.Samples),max(32,round(.10*app.Rate)));
            first=max(1,last-width+1);
            frame=app.Samples(first:last);
            if numel(frame)<width,frame=[zeros(width-numel(frame),1);frame];end
            [power,frequency]=periodogram(frame,hann(width,'periodic'), ...
                2^nextpow2(width),app.Rate,'power');
            selected=frequency>=20 & frequency<=min(20000,app.Rate/2);
            app.Trace.XData=frequency(selected);
            app.Trace.YData=pow2db(max(2*power(selected),1e-9));
            app.Axes.XLim=[20 max(21,min(20000,app.Rate/2))];
            title(app.Axes,sprintf('Live spectrum · %s · %.2f s', ...
                app.Label,(last-1)/app.Rate),'FontSize',10);
        end

        function close(app)
            app.Closed=true;app.Samples=[];app.Source=[];
        end
    end
    methods (Access=private)
        function tick(app,source,event,revision,previous,finishing)
            if app.Closed || revision~=app.Revision,return;end
            if ~finishing && ~isplaying(source),return;end
            if ~app.Closed && revision==app.Revision
                sample=source.CurrentSample;
                if ~finishing && sample<=1,return;end
                if finishing && sample<=1
                    sample=app.LastSample;
                    if numel(app.Samples)-sample<=.2*app.Rate,sample=numel(app.Samples);end
                end
                app.update(sample);
            end
            if ~isempty(previous),previous(source,event);end
        end
    end
end
