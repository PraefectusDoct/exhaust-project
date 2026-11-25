classdef EngineMechanismView < handle
    %ENGINEMECHANISMVIEW Lightweight, orbitable educational engine cutaway.
    properties (SetAccess=private)
        Axes
        IntakeAxes
    end
    properties (Access=private)
        Parent
        Status
        PlateStatus
        ExampleSlider
        ExampleButton
        Pistons
        Rods
        Crank
        Plate
        PlateBase
        Air
        Clock=[]
        Phase=[]
        LastTime=0
        LastRPM=0
        LastThrottle=0
        ExampleTimer=[]
        ExampleClock
        ExampleActive=false
        Slowdown=40
        DisplayCeiling=120
    end
    methods
        function app=EngineMechanismView(parent,intakeParent,controlsParent)
            app.Parent=parent;
            grid=uigridlayout(parent,[3 1],'RowHeight',{28,'1x',42}, ...
                'Padding',[8 8 8 8],'RowSpacing',5);
            uilabel(grid,'Text','V8 cutaway — gold pistons, orange crank/rods. Drag to orbit; scroll to zoom.', ...
                'WordWrap','on');
            app.Axes=uiaxes(grid,'Tag','EngineMechanismAxes');
            app.Status=uilabel(grid,'Text','No generated preview. Animate example works without audio.', ...
                'WordWrap','on','Tag','EngineMechanismStatus');
            tools=uigridlayout(controlsParent,[2 3],'RowHeight',{30,26}, ...
                'ColumnWidth',{110,140,'1x'},'Padding',[0 0 0 0],'RowSpacing',4);
            uibutton(tools,'Text','Reset view','ButtonPushedFcn',@(~,~)app.resetView(), ...
                'Tag','ResetEngineCamera','Tooltip','Reset both engine and intake cameras. Drag either view to rotate independently.');
            app.ExampleButton=uibutton(tools,'Text','Animate example','ButtonPushedFcn',@(~,~)app.toggleExample(), ...
                'Tag','EngineMotionExample','Tooltip','Run a silent 1600-RPM illustration. It does not change the throttle graph, simulation or sound. Playback or seeking returns to the generated preview.');
            uilabel(tools,'Text','Visual rotation is slowed 40× and capped at 120 display RPM.', ...
                'WordWrap','on');
            note=uilabel(tools,'Text','Educational geometry only. Audio speed is unchanged; example controls do not edit the throttle graph.', ...
                'WordWrap','on');note.Layout.Row=2;note.Layout.Column=[1 3];
            intake=uigridlayout(intakeParent,[4 1],'RowHeight',{28,'1x',26,40}, ...
                'Padding',[8 8 8 8],'RowSpacing',4);
            uilabel(intake,'Text','Intake butterfly — blue plate opens with pedal input; drag to orbit.', ...
                'WordWrap','on');
            app.IntakeAxes=uiaxes(intake,'Tag','EngineIntakeAxes');
            app.PlateStatus=uilabel(intake,'Text','Throttle plate','Tag','EngineThrottleStatus');
            demo=uigridlayout(intake,[1 2],'ColumnWidth',{170,'1x'},'Padding',[0 0 12 0]);
            uilabel(demo,'Text','Example-only throttle (%)');
            app.ExampleSlider=uislider(demo,'Limits',[0 100],'Value',35,'Enable','off', ...
                'MajorTicks',[0 50 100],'MinorTicks',[],'Tag','EngineExampleThrottle', ...
                'Tooltip','Moves only the throttle plate in the silent example. Engine speed is held at 1600 RPM for illustration.', ...
                'ValueChangedFcn',@(~,~)app.exampleTick(), ...
                'ValueChangingFcn',@(~,event)app.exampleTick(event.Value));
            app.buildGeometry();app.resetView();app.draw(0,0);
            app.Axes.DeleteFcn=@(~,~)app.close();
        end

        function setTimeline(app,time,rpm)
            [clock,index]=unique(time(:),'stable');
            rpm=rpm(index);
            app.Clock=clock;
            app.Phase=2*pi*cumtrapz(clock,min(app.DisplayCeiling,max(0,rpm(:))/app.Slowdown))/60;
        end

        function clear(app)
            app.stopExample();app.Clock=[];app.Phase=[];
            app.LastTime=0;app.LastRPM=0;app.LastThrottle=0;
            app.Status.Text='Preview needs generation. The silent motion example is available.';
            if app.visible(),app.draw(0,0);end
        end

        function seek(app,time,rpm,throttle)
            app.stopExample();app.LastTime=time;app.LastRPM=rpm;
            app.LastThrottle=max(0,min(1,throttle));
            if isempty(app.Clock)
                app.Status.Text='No generated motion yet. Animate example works without audio.';
            else
                app.Status.Text=sprintf('Audio preview %.2f s | %.0f RPM | throttle %.0f%% | illustrative geometry, no valve/combustion model.', ...
                    time,rpm,100*app.LastThrottle);
            end
            if app.visible(),app.draw(app.phaseAt(time),app.LastThrottle);end
        end

        function refresh(app)
            if ~app.visible(),return;end
            if app.ExampleActive,app.exampleTick();
            else,app.seek(app.LastTime,app.LastRPM,app.LastThrottle);end
        end

        function resetView(app)
            ax=app.Axes;ax.CameraPosition=[6 4.8 7];ax.CameraTarget=[0 1 0];
            ax.CameraUpVector=[0 1 0];ax.CameraViewAngle=27;
            ax=app.IntakeAxes;ax.CameraPosition=[3 4.6 4.8];ax.CameraTarget=[0 3.35 0];
            ax.CameraUpVector=[0 1 0];ax.CameraViewAngle=26;
        end

        function close(app)
            app.stopExample();
            if ~isempty(app.ExampleTimer) && isvalid(app.ExampleTimer)
                delete(app.ExampleTimer);
            end
            app.ExampleTimer=[];
        end
    end
    methods (Access=private)
        function yes=visible(app)
            yes=isgraphics(app.Axes);node=app.Parent;
            while yes && ~isempty(node) && isgraphics(node)
                if isprop(node,'Visible') && strcmp(node.Visible,'off'),yes=false;end
                if isa(node,'matlab.ui.container.Tab')
                    yes=yes && node.Parent.SelectedTab==node;
                end
                node=node.Parent;
            end
        end

        function angle=phaseAt(app,time)
            angle=0;
            if numel(app.Clock)>1
                query=max(app.Clock(1),min(app.Clock(end),time));
                angle=interp1(app.Clock,app.Phase,query,'linear');
            end
        end

        function toggleExample(app)
            if app.ExampleActive
                app.stopExample();app.seek(app.LastTime,app.LastRPM,app.LastThrottle);return
            end
            app.ExampleActive=true;app.ExampleClock=tic;
            app.ExampleButton.Text='Stop example';app.ExampleSlider.Enable='on';
            if isempty(app.ExampleTimer) || ~isvalid(app.ExampleTimer)
                app.ExampleTimer=timer('ExecutionMode','fixedRate','BusyMode','drop', ...
                    'Period',.05,'Name','EngineMechanismExample', ...
                    'TimerFcn',@(~,~)app.exampleTick());
            end
            start(app.ExampleTimer);app.exampleTick();
        end

        function stopExample(app)
            if ~app.ExampleActive,return;end
            app.ExampleActive=false;
            if ~isempty(app.ExampleTimer) && isvalid(app.ExampleTimer),stop(app.ExampleTimer);end
            if isgraphics(app.ExampleButton),app.ExampleButton.Text='Animate example';end
            if isgraphics(app.ExampleSlider),app.ExampleSlider.Enable='off';end
        end

        function exampleTick(app,varargin)
            if ~app.ExampleActive || ~isgraphics(app.Axes),return;end
            if ~app.visible(),app.stopExample();return;end
            throttle=app.ExampleSlider.Value;
            if ~isempty(varargin),throttle=varargin{1};app.ExampleSlider.Value=throttle;end
            app.Status.Text=sprintf('Silent motion example | 1600 RPM | throttle %.0f%% | illustration only; audio and throttle graph unchanged.',throttle);
            if app.visible()
                angle=2*pi*(1600/app.Slowdown)/60*toc(app.ExampleClock);
                app.draw(angle,throttle/100);drawnow limitrate nocallbacks
            end
        end

        function draw(app,angle,throttle)
            state=engineMechanismState(angle,throttle);
            for k=1:8
                matrix=eye(4);matrix(1:3,4)=state.piston(k,:)';
                app.Pistons(k).Matrix=matrix;
                set(app.Rods(k),'XData',[state.crankPin(k,1) state.piston(k,1)], ...
                    'YData',[state.crankPin(k,2) state.piston(k,2)], ...
                    'ZData',[state.crankPin(k,3) state.piston(k,3)]);
            end
            for k=1:4
                set(app.Crank(k),'XData',[0 state.crankPin(k,1)], ...
                    'YData',[0 state.crankPin(k,2)],'ZData',[state.crankPin(k,3) state.crankPin(k,3)]);
            end
            theta=deg2rad(state.throttleAngleDegrees);
            rotation=[cos(theta) -sin(theta) 0;sin(theta) cos(theta) 0;0 0 1];
            points=app.PlateBase*rotation';points(:,2)=points(:,2)+3.35;
            app.Plate.Vertices=points;
            app.Air.UData=.15+.8*throttle;
            app.PlateStatus.Text=sprintf('Pedal %.0f%%  |  illustrated plate angle %.1f° (idle opening retained)', ...
                throttle*100,state.throttleAngleDegrees);
        end

        function buildGeometry(app)
            ax=app.Axes;hold(ax,'on');
            ax.XLim=[-2.3 2.3];ax.YLim=[-.7 2.9];ax.ZLim=[-2.7 2.7];
            daspect(ax,[1 1 1]);axis(ax,'vis3d');ax.Visible='off';
            ax.Interactions=[rotateInteraction zoomInteraction];
            ax.Projection='perspective';
            state=engineMechanismState(0,0);
            app.Pistons=gobjects(8,1);app.Rods=gobjects(8,1);app.Crank=gobjects(4,1);
            [cx,cy,cz]=cylinder(.11,24);cz=4.4*cz-2.2;
            surf(ax,cx,cy,cz,'FaceColor',[.45 .48 .52],'EdgeColor','none','HitTest','off');
            for k=1:8
                unit=state.bankAxis(k,:);perpendicular=[unit(2) -unit(1) 0];
                z=state.crankPin(k,3);
                [x,y,w]=cylinder(.255,24);
                tubeX=x*perpendicular(1)+(1.05+.95*w)*unit(1);
                tubeY=x*perpendicular(2)+(1.05+.95*w)*unit(2);
                surf(ax,tubeX,tubeY,y+z,'FaceColor',[.55 .60 .65], ...
                    'FaceAlpha',.10,'EdgeColor',[.4 .45 .5],'EdgeAlpha',.18,'HitTest','off');
                app.Pistons(k)=hgtransform(ax,'Tag',sprintf('EnginePiston%d',k));
                [x,y,w]=cylinder(.235,24);height=.18*(w-.5);
                surface('Parent',app.Pistons(k),'XData',x*perpendicular(1)+height*unit(1), ...
                    'YData',x*perpendicular(2)+height*unit(2),'ZData',y, ...
                    'FaceColor',[.92 .68 .22],'EdgeColor','none','HitTest','off');
                phi=linspace(0,2*pi,25)';ring=.235*cos(phi);depth=.235*sin(phi);
                patch('Parent',app.Pistons(k),'XData',ring*perpendicular(1)+.09*unit(1), ...
                    'YData',ring*perpendicular(2)+.09*unit(2),'ZData',depth, ...
                    'FaceColor',[1 .8 .35],'EdgeColor','none','HitTest','off');
                app.Rods(k)=plot3(ax,[0 0],[0 0],[0 0],'Color',[.95 .45 .15], ...
                    'LineWidth',5,'HitTest','off','Tag',sprintf('EngineRod%d',k));
            end
            for k=1:4
                app.Crank(k)=plot3(ax,[0 0],[0 0],[0 0],'Color',[1 .35 .12], ...
                    'LineWidth',9,'HitTest','off','Tag',sprintf('EngineCrankThrow%d',k));
            end
            plot3(ax,[0 0],[2.5 2.5],[-1.6 1.6], ...
                'Color',[.3 .5 .65],'LineWidth',8,'HitTest','off');
            for k=1:8
                head=2.03*state.bankAxis(k,:);head(3)=state.crankPin(k,3);
                plot3(ax,[0 head(1)],[2.5 head(2)],[head(3) head(3)], ...
                    'Color',[.3 .5 .65],'LineWidth',3,'HitTest','off');
            end
            text(ax,-1,-.6,2.5,'CRANKSHAFT','FontSize',11,'Color',[1 .6 .3],'HitTest','off');
            hold(ax,'off');
            ax=app.IntakeAxes;hold(ax,'on');
            ax.XLim=[-1.8 2.4];ax.YLim=[2.6 4.1];ax.ZLim=[-.85 .85];
            daspect(ax,[1 1 1]);axis(ax,'vis3d');ax.Visible='off';
            ax.Interactions=[rotateInteraction zoomInteraction];ax.Projection='perspective';
            phi=linspace(0,2*pi,40)';app.PlateBase=[zeros(size(phi)) .48*cos(phi) .48*sin(phi)];
            app.Plate=patch(ax,'Vertices',app.PlateBase,'Faces',1:numel(phi), ...
                'FaceColor',[.15 .65 1],'EdgeColor',[.6 .85 1],'LineWidth',1.5, ...
                'HitTest','off','Tag','EngineThrottlePlate');
            [y,z,x]=cylinder(.5,32);x=2.1*x-1.05;
            surf(ax,x,y+3.35,z,'FaceColor',[.5 .55 .6],'FaceAlpha',.10, ...
                'EdgeColor','none','HitTest','off');
            plot3(ax,[0 0],[3.35 3.35],[-.58 .58],'Color',[.65 .75 .85],'LineWidth',3,'HitTest','off');
            app.Air=quiver3(ax,1.15,3.35,0,.5,0,0,0,'Color',[.2 .7 1], ...
                'LineWidth',2.5,'MaxHeadSize',1,'HitTest','off');hold(ax,'off');
        end
    end
end
