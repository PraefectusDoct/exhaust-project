function drawEnginePositionGauge(axesHandles,distanceMiles,routeMiles)
%DRAWENGINEPOSITIONGAUGE Move a flat coupe icon along a linear distance scale.
for ax=reshape(axesHandles,1,[])
    if ~isgraphics(ax),continue;end
    road=getappdata(ax,'EnginePositionGaugeWidgets');
    if isempty(road) || ~isgraphics(road.car)
        cla(ax);hold(ax,'on');
        patch(ax,[.10 .90 .90 .10],[.23 .23 .60 .60],[.26 .29 .33],'EdgeColor','none');
        plot(ax,[.10 .90],[.40 .40],'--','Color',[.69 .71 .74],'LineWidth',1);
        plot(ax,[.10 .10],[.23 .60],'Color',[.85 .87 .89],'LineWidth',1.5);
        plot(ax,[.90 .90],[.23 .60],'Color',[.85 .87 .89],'LineWidth',1.5);
        % Low roof, long hood and short deck evoke the Challenger silhouette.
        carX=[-.051 -.049 -.032 -.021 .009 .025 .046 .052 .051 -.051];
        carY=[.33 .43 .46 .57 .57 .47 .45 .40 .33 .33];
        road.car=patch(ax,carX,carY,[.98 .55 .20],'EdgeColor',[.18 .19 .20], ...
            'Tag','RoadCarSilhouette');
        windowX=[-.023 -.016 .007 .019];
        road.windows=patch(ax,windowX,[.46 .54 .54 .46],[.17 .23 .30],'EdgeColor','none');
        road.wheels=plot(ax,[-.031 .032],[.32 .32],'o','MarkerFaceColor',[.12 .14 .16], ...
            'MarkerEdgeColor',[.77 .79 .81],'MarkerSize',6);
        road.carX=carX;road.windowX=windowX;
        road.distance=text(ax,.5,.83,'','HorizontalAlignment','center','FontWeight','bold');
        text(ax,.10,.07,'Start','HorizontalAlignment','left');
        road.scale=text(ax,.90,.07,'','HorizontalAlignment','right');
        xlim(ax,[0 1]);ylim(ax,[0 1]);axis(ax,'off');
        ax.Toolbar.Visible='off';
        disableDefaultInteractivity(ax);
        setappdata(ax,'EnginePositionGaugeWidgets',road);
    end
    x=.10+.80*min(1,max(0,distanceMiles/routeMiles));
    road.car.XData=road.carX+x;
    road.windows.XData=road.windowX+x;
    road.wheels.XData=[-.031 .032]+x;
    road.distance.String=['Predicted distance   ' formatDistance(distanceMiles)];
    road.scale.String=formatDistance(routeMiles);
end
end

function label=formatDistance(miles)
if miles<1
    label=sprintf('%.0f ft',5280*miles);
else
    label=sprintf('%.2f mi',miles);
end
end
