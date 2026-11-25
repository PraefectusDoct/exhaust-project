function drawEngineFuelGauge(axesHandles,gallons,capacity,detail)
%DRAWENGINEFUELGAUGE Update fuel level and economy on the preview clock.
for ax=reshape(axesHandles,1,[])
    if ~isgraphics(ax),continue;end
    gauge=getappdata(ax,'EngineFuelGaugeWidgets');
    if isempty(gauge) || ~isgraphics(gauge.bar)
        cla(ax);hold(ax,'on');
        patch(ax,[0 1 1 0],[.46 .46 .65 .65],[.25 .28 .32],'EdgeColor','none');
        gauge.bar=patch(ax,[0 0 0 0],[.46 .46 .65 .65],[.25 .72 .52],'EdgeColor','none');
        gauge.amount=text(ax,.5,.84,'','HorizontalAlignment','center','FontWeight','bold');
        gauge.detail=text(ax,.5,.22,'','HorizontalAlignment','center');
        xlim(ax,[0 1]);ylim(ax,[0 1]);axis(ax,'off');
        setappdata(ax,'EngineFuelGaugeWidgets',gauge);
    end
    fraction=gallons/capacity;
    gauge.bar.XData=[0 fraction fraction 0];
    if fraction<=.1
        gauge.bar.FaceColor=[1 .55 .23];
    else
        gauge.bar.FaceColor=[.25 .72 .52];
    end
    if gallons>0 && gallons<.1
        amount=sprintf('%.3f',gallons);
    else
        amount=sprintf('%.2f',gallons);
    end
    gauge.amount.String=sprintf('Estimated fuel   %s / %.1f US gal',amount,capacity);
    gauge.detail.String=detail;
end
end
