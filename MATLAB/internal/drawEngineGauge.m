function drawEngineGauge(axesHandles,rpm,gear,limit,caption)
%DRAWENGINEGAUGE Render matching gauges without moving live axes between tabs.
for ax=reshape(axesHandles,1,[])
    if ~isgraphics(ax),continue;end
    widgets=getappdata(ax,'EngineGaugeWidgets');
    if isempty(widgets) || ~isgraphics(widgets.needle) || widgets.limit~=limit
        cla(ax);hold(ax,'on');
        theta=linspace(225,-45,200)*pi/180;
        plot(ax,cos(theta),sin(theta),'LineWidth',2);
        ticks=gobjects(0);
        for tick=0:1000:limit
            angle=(225-270*tick/limit)*pi/180;
            plot(ax,[.88 1]*cos(angle),[.88 1]*sin(angle));
            ticks(end+1)=text(ax,1.15*cos(angle),1.15*sin(angle),sprintf('%g',tick/1000), ...
                'HorizontalAlignment','center'); %#ok<AGROW>
        end
        widgets=struct('needle',plot(ax,[0 0],[0 0],'LineWidth',3), ...
            'gear',text(ax,0,-.25,'','HorizontalAlignment','center'), ...
            'rpm',text(ax,0,-.67,'','HorizontalAlignment','center'), ...
            'ticks',ticks,'limit',limit);
        hold(ax,'off');axis(ax,'equal');
        xlim(ax,[-1.4 1.4]);ylim(ax,[-1.1 1.35]);axis(ax,'off');
        setappdata(ax,'EngineGaugeWidgets',widgets);
    end
    width=ax.Position(3);
    set(widgets.ticks,'FontSize',max(10,min(20,width/30)));
    widgets.gear.FontSize=max(16,min(40,width/14));
    widgets.rpm.FontSize=max(10,min(20,width/24));
    angle=(225-270*rpm/limit)*pi/180;
    widgets.needle.XData=[0 .8*cos(angle)];widgets.needle.YData=[0 .8*sin(angle)];
    widgets.gear.String=sprintf('Gear %d',gear);
    widgets.rpm.String=sprintf('%.0f RPM',rpm);
    title(ax,caption,'FontSize',max(10,min(16,width/35)));
end
end
