function drawEngineSpeedGauge(axesHandles,mph,limit)
%DRAWENGINESPEEDGAUGE Cached speedometer widgets beside the RPM/gear cluster.
for ax=reshape(axesHandles,1,[])
    if ~isgraphics(ax),continue;end
    widgets=getappdata(ax,'EngineSpeedGaugeWidgets');
    if isempty(widgets) || ~isgraphics(widgets.needle) || widgets.limit~=limit
        cla(ax);hold(ax,'on');theta=linspace(225,-45,200)*pi/180;
        plot(ax,cos(theta),sin(theta),'LineWidth',2,'Color',[.2 .75 .45]);
        ticks=gobjects(0);step=max(20,20*ceil(limit/240));
        for value=0:step:limit
            angle=(225-270*value/limit)*pi/180;
            plot(ax,[.88 1]*cos(angle),[.88 1]*sin(angle),'Color',[.3 .8 .5]);
            ticks(end+1)=text(ax,1.15*cos(angle),1.15*sin(angle),sprintf('%g',value), ...
                'HorizontalAlignment','center'); %#ok<AGROW>
        end
        widgets=struct('needle',plot(ax,[0 0],[0 0],'LineWidth',3,'Color',[.2 .9 .5]), ...
            'value',text(ax,0,-.25,'','HorizontalAlignment','center'), ...
            'units',text(ax,0,-.65,'MPH','HorizontalAlignment','center'), ...
            'ticks',ticks,'limit',limit);
        hold(ax,'off');axis(ax,'equal');xlim(ax,[-1.4 1.4]);ylim(ax,[-1.1 1.35]);axis(ax,'off');
        setappdata(ax,'EngineSpeedGaugeWidgets',widgets);
    end
    width=ax.Position(3);set(widgets.ticks,'FontSize',max(8,min(16,width/30)));
    widgets.value.FontSize=max(16,min(40,width/12));widgets.units.FontSize=max(10,min(20,width/24));
    angle=(225-270*max(0,mph)/limit)*pi/180;
    widgets.needle.XData=[0 .8*cos(angle)];widgets.needle.YData=[0 .8*sin(angle)];
    widgets.value.String=sprintf('%.1f',mph);
    title(ax,'Estimated MPH','FontSize',max(9,min(15,width/28)));
end
end
