classdef EngineMechanismView < handle
    %ENGINEMECHANISMVIEW Animated 2D engine and intake cutaways shown in three-quarter view.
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
        PistonBody
        PistonCap
        PistonBodyFrames
        PistonCapFrames
        CenterFrames
        PinFrames
        CrankOrigins
        Sweep
        ExposureSteps
        EngineProjection
        IntakeProjection
        LastDrawnThrottle=NaN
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
        PoseCount=360
        ReferenceFPS=60
        Slowdown=28
        MaximumSweepRPM=7000
    end
    methods
        function app=EngineMechanismView(parent,intakeParent,controlsParent)
            app.Parent=parent;
            grid=uigridlayout(parent,[3 1],'RowHeight',{28,'1x',42}, ...
                'Padding',[8 8 8 8],'RowSpacing',5);
            uilabel(grid,'Text','V8 cutaway — gold pistons, orange crank/rods. Fixed three-quarter view.', ...
                'WordWrap','on');
            app.Axes=uiaxes(grid,'Tag','EngineMechanismAxes');
            app.Status=uilabel(grid,'Text','No generated preview. Animate example works without audio.', ...
                'WordWrap','on','Tag','EngineMechanismStatus');
            tools=uigridlayout(controlsParent,[2 3],'RowHeight',{30,26}, ...
                'ColumnWidth',{110,140,'1x'},'Padding',[0 0 0 0],'RowSpacing',4);
            uibutton(tools,'Text','Reset view','ButtonPushedFcn',@(~,~)app.resetView(), ...
                'Tag','ResetEngineCamera','Tooltip','Reset the zoom on both cutaways.');
            app.ExampleButton=uibutton(tools,'Text','Animate example','ButtonPushedFcn',@(~,~)app.toggleExample(), ...
                'Tag','EngineMotionExample','Tooltip','Run a silent 1600-RPM illustration. It does not change the throttle graph, simulation or sound. Playback or seeking returns to the generated preview.');
            uilabel(tools,'Text','Slowed poses with motion sweeps based on a 60 FPS frame.', ...
                'WordWrap','on');
            note=uilabel(tools,'Text','Educational geometry only. Audio speed is unchanged; example controls do not edit the throttle graph.', ...
                'WordWrap','on');note.Layout.Row=2;note.Layout.Column=[1 3];
            intake=uigridlayout(intakeParent,[4 1],'RowHeight',{28,'1x',26,40}, ...
                'Padding',[8 8 8 8],'RowSpacing',4);
            uilabel(intake,'Text','Intake butterfly — blue plate opens with pedal input.', ...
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
            app.buildGeometry();app.resetView();app.draw(0,0,0);
            app.Axes.DeleteFcn=@(~,~)app.close();
        end

        function setTimeline(app,time,rpm)
            [clock,index]=unique(time(:),'stable');
            rpm=rpm(index);
            app.Clock=clock;
            app.Phase=2*pi*cumtrapz(clock,min(app.MaximumSweepRPM,max(0,rpm(:))))/(60*app.Slowdown);
        end

        function clear(app)
            app.stopExample();app.Clock=[];app.Phase=[];
            app.LastTime=0;app.LastRPM=0;app.LastThrottle=0;
            app.Status.Text='Preview needs generation. The silent motion example is available.';
            if app.visible(),app.draw(0,0,0);end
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
            if app.visible(),app.draw(app.phaseAt(time),app.LastThrottle,rpm);end
        end

        function refresh(app)
            if ~app.visible(),return;end
            if app.ExampleActive,app.exampleTick();
            else,app.seek(app.LastTime,app.LastRPM,app.LastThrottle);end
        end

        function resetView(app)
            xlim(app.Axes,[-2.5 2.5]); ylim(app.Axes,[-1.35 2.75]);
            xlim(app.IntakeAxes,[-1.4 1.8]); ylim(app.IntakeAxes,[-.9 .9]);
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
            displayRPM=1600/app.Slowdown;
            angle=2*pi*displayRPM/60*toc(app.ExampleClock);
            app.draw(angle,throttle/100,1600);
            drawnow limitrate nocallbacks
        end

        function draw(app,angle,throttle,rpm)
            frame=round(angle/(2*pi)*app.PoseCount);
            index=mod(frame,app.PoseCount)+1;
            centers=app.CenterFrames(:,:,index);
            pins=app.PinFrames(:,:,index);
            app.PistonBody.Vertices=app.PistonBodyFrames(:,:,index);
            app.PistonCap.Vertices=app.PistonCapFrames(:,:,index);
            app.setSegments(app.Rods,pins,centers);
            app.setSegments(app.Crank,app.CrankOrigins,(pins(1:4,:)+pins(5:8,:))/2);

            % Exposure is based on physical RPM, independent of display speed.
            % Sample from the same stored poses and draw a faint piston trail.
            rpmBin=round(max(0,min(app.MaximumSweepRPM,rpm))/100)+1;
            trail=mod(frame-app.ExposureSteps(rpmBin,:),app.PoseCount)+1;
            x=squeeze(app.CenterFrames(:,1,trail))';
            y=squeeze(app.CenterFrames(:,2,trail))';
            x(end+1,:)=NaN;
            y(end+1,:)=NaN;
            set(app.Sweep,'XData',x(:),'YData',y(:));

            if throttle==app.LastDrawnThrottle,return;end
            app.LastDrawnThrottle=throttle;
            throttleAngle=3+82*throttle;
            theta=deg2rad(throttleAngle);
            plateY=app.PlateBase(:,1);
            plate=[-sin(theta)*plateY cos(theta)*plateY app.PlateBase(:,2)];
            app.Plate.Vertices=plate*app.IntakeProjection;
            arrowLength=.15+.6*throttle;
            arrow=[0 0 0;arrowLength 0 0;arrowLength-.10 .065 0; ...
                arrowLength 0 0;arrowLength-.10 -.065 0];
            arrow=arrow+[1.14 0 0];
            arrow=arrow*app.IntakeProjection;
            set(app.Air,'XData',arrow(:,1),'YData',arrow(:,2));
            app.PlateStatus.Text=sprintf('Pedal %.0f%%  |  illustrated plate angle %.1f° (idle opening retained)', ...
                throttle*100,throttleAngle);
        end

        function buildGeometry(app)
            engineViewpoint=[6 3.8 7];
            app.EngineProjection=app.projection(engineViewpoint);
            app.IntakeProjection=app.projection([3 1.25 4.8]);
            ax=app.Axes;
            app.prepareAxes(ax);
            p=app.EngineProjection;
            state=engineMechanismState(0,0);
            phi=(0:15)'*2*pi/16;
            shaft=[0 0 -2.18;0 0 2.18]*p;
            plot(ax,shaft(:,1),shaft(:,2),'Color',[.55 .59 .64],'LineWidth',8,'HitTest','off');
            rail=[0 2.5 -1.6;0 2.5 1.6]*p;
            plot(ax,rail(:,1),rail(:,2),'Color',[.3 .5 .65],'LineWidth',5,'HitTest','off');
            bodyOffsets=zeros(256,2);
            capOffsets=zeros(128,2);
            for k=1:8
                unit=state.bankAxis(k,:);
                tangent=[unit(2) -unit(1) 0];
                ring=(cos(phi)*tangent+[zeros(16,2) sin(phi)])*p;
                direction=unit*p;
                across=[-direction(2) direction(1)]/norm(direction);
                [~,edgeA]=min(ring*across');
                [~,edgeB]=max(ring*across');
                edges=ring([edgeA edgeB],:);
                center=[0 0 state.crankPin(k,3)]*p;
                boreBottom=center+1.0*direction;
                boreTop=center+2.03*direction;
                bore=.27*[edges;flipud(edges)]+[repmat(boreBottom,2,1);repmat(boreTop,2,1)];
                app.flatPatch(ax,bore,[.20 .23 .26],[.38 .43 .48]);
                app.flatPatch(ax,boreTop+.27*ring,[.26 .30 .34],[.45 .50 .55]);
                runner=[[0 2.5 state.crankPin(k,3)]*p;boreTop];
                plot(ax,runner(:,1),runner(:,2),'Color',[.3 .5 .65], ...
                    'LineWidth',2,'HitTest','off');
                % Use the full silhouette of a short cylinder and put its
                % visible end on the side that faces this fixed viewpoint.
                ends=.23*[ring;ring]+[-.10*ones(16,1);.10*ones(16,1)]*direction;
                hull=convhull(ends(:,1),ends(:,2));
                hull=hull(1:end-1);
                rows=16*(k-1)+(1:16);
                faceSign=sign(dot(unit,engineViewpoint));
                capOffsets(rows,:)=.23*ring+faceSign*.10*direction;
                bodyRows=32*(k-1)+(1:32);
                bodyOffsets(bodyRows,:)=ends(hull([1:end repmat(end,1,32-numel(hull))]),:);
            end
            app.Sweep=plot(ax,NaN,NaN,'Color',[.47 .36 .23],'LineWidth',8, ...
                'HitTest','off','Tag','EnginePistonSweep');
            app.Crank=plot(ax,NaN,NaN,'Color',[1 .35 .12],'LineWidth',7,'HitTest','off');
            app.Rods=plot(ax,NaN,NaN,'Color',[.95 .45 .15],'LineWidth',4,'HitTest','off');
            app.PistonBody=patch(ax,'Vertices',bodyOffsets, ...
                'Faces',reshape(1:256,32,[])','FaceColor',[.77 .48 .12], ...
                'EdgeColor','none','HitTest','off','Tag','EnginePistonBodies');
            app.PistonCap=patch(ax,'Vertices',capOffsets, ...
                'Faces',reshape(1:128,16,[])','FaceColor',[1 .78 .32], ...
                'EdgeColor',[.83 .56 .16],'HitTest','off','Tag','EnginePistonCaps');
            app.buildPoseTable(bodyOffsets,capOffsets,state);
            label=[-1 -.58 2.25]*p;
            text(ax,label(1),label(2),'CRANKSHAFT','FontSize',10, ...
                'Color',[1 .6 .3],'HorizontalAlignment','center','HitTest','off');

            ax=app.IntakeAxes;
            app.prepareAxes(ax);
            p=app.IntakeProjection;
            phi=(0:31)'*2*pi/32;
            ring=.5*[zeros(32,1) cos(phi) sin(phi)]*p;
            left=ring+[-1.05 0 0]*p;
            right=ring+[1.05 0 0]*p;
            duct=[left;right];
            hull=convhull(duct(:,1),duct(:,2));
            app.flatPatch(ax,duct(hull,:),[.21 .23 .26],[.42 .46 .50]);
            app.flatPatch(ax,left,[.16 .18 .20],[.42 .46 .50]);
            app.flatPatch(ax,right,[.17 .19 .21],[.42 .46 .50]);

            app.PlateBase=.48*[cos(phi) sin(phi)];
            app.Plate=app.flatPatch(ax,.96*ring,[.15 .65 1],[.6 .85 1]);
            app.Plate.Tag='EngineThrottlePlate';
            pivot=[0 0 -.56;0 0 .56]*p;
            plot(ax,pivot(:,1),pivot(:,2),'Color',[.65 .75 .85],'LineWidth',2,'HitTest','off');
            app.Air=plot(ax,NaN,NaN,'Color',[.2 .7 1],'LineWidth',2,'HitTest','off');
        end

        function buildPoseTable(app,bodyOffsets,capOffsets,state)
            count=app.PoseCount;
            p=app.EngineProjection;
            app.CrankOrigins=[zeros(4,2) state.crankPin(1:4,3)+.07]*p;
            app.CenterFrames=zeros(8,2,count);
            app.PinFrames=zeros(8,2,count);
            app.PistonBodyFrames=zeros(256,2,count);
            app.PistonCapFrames=zeros(128,2,count);
            for k=1:count
                pose=engineMechanismState(2*pi*(k-1)/count,0);
                centers=pose.piston*p;
                displacement=repelem(centers,16,1);
                app.CenterFrames(:,:,k)=centers;
                app.PinFrames(:,:,k)=pose.crankPin*p;
                app.PistonBodyFrames(:,:,k)=bodyOffsets+repelem(centers,32,1);
                app.PistonCapFrames(:,:,k)=capOffsets+displacement;
            end
            % Half-frame exposure, equivalent to a 180-degree shutter.
            revolutions=(0:100:app.MaximumSweepRPM)'/(120*app.ReferenceFPS);
            app.ExposureSteps=round(count*min(1,revolutions)*linspace(0,1,9));
        end
    end

    methods (Static,Access=private)
        function basis=projection(towardViewer)
            normal=towardViewer/norm(towardViewer);
            right=cross([0 1 0],normal);
            right=right/norm(right);
            up=cross(normal,right);
            basis=[right' up'];
        end

        function prepareAxes(ax)
            hold(ax,'on');view(ax,2);
            daspect(ax,[1 1 1]);
            ax.Visible='off';
            ax.Interactions=zoomInteraction;
            ax.SortMethod='childorder';
            ax.Toolbar.Visible='off';
        end

        function shape=flatPatch(ax,points,fill,edge)
            shape=patch(ax,'Vertices',points,'Faces',1:size(points,1), ...
                'FaceColor',fill,'EdgeColor',edge,'HitTest','off');
        end

        function setSegments(line,from,to)
            separator=nan(1,size(from,1));
            x=[from(:,1)';to(:,1)';separator];
            y=[from(:,2)';to(:,2)';separator];
            set(line,'XData',x(:),'YData',y(:));
        end
    end
end
