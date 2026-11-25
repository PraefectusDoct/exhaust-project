classdef EngineTaskView < dynamicprops
    %ENGINETASKVIEW Durable background jobs and a nonmodal footer status strip.
    % run(name,compute,args,onComplete,onError[,onProgress]) replaces same-name
    % work. compute must be a worker-safe static function with sendProgress last.
    properties (SetAccess=private)
        UIFigure
        Running = false
    end
    properties (Access=private)
        ProgressGrid
        StatusLabel
        ProgressLabel
        BarTrack
        BarGrid
        ProgressFill
        CancelButton
        FigureListener
        TaskNames = {}
        Closed = false
    end
    methods
        function app = EngineTaskView(parent,fig,barParent)
            arguments
                parent
                fig = ancestor(parent,'figure')
                barParent = []
            end
            app.UIFigure = fig;
            app.ProgressGrid = uigridlayout(parent,[1 2], ...
                'ColumnWidth',{'1x',48},'RowHeight',{'1x'}, ...
                'Padding',[4 0 4 0],'ColumnSpacing',4,'Visible','off');
            app.StatusLabel = uilabel(app.ProgressGrid,'Text','', ...
                'HorizontalAlignment','right','Tag','EngineBackgroundStatus');
            app.StatusLabel.Layout.Column = 1;
            app.ProgressLabel = uilabel(app.ProgressGrid,'Text','', ...
                'HorizontalAlignment','right','Tag','EngineBackgroundPercent');
            app.ProgressLabel.Layout.Column = 2;
            if ~isempty(barParent)
                app.BarGrid=uigridlayout(barParent,[1 2], ...
                    'ColumnWidth',{'1x',118},'Padding',[4 2 4 2],'Visible','off');
                app.BarTrack=uigridlayout(app.BarGrid,[1 2], ...
                    'Padding',[0 0 0 0],'ColumnSpacing',0, ...
                    'ColumnWidth',{0,'1x'},'RowHeight',{'1x'}, ...
                    'BackgroundColor',[.75 .75 .75],'Tag','EngineProgressBar');
                app.ProgressFill=uilabel(app.BarTrack,'Text','', ...
                    'BackgroundColor',[.12 .45 .72],'Tag','EngineProgressFill');
                app.ProgressFill.Layout.Column=1;
                app.CancelButton=uibutton(app.BarGrid,'Text','Cancel calculation', ...
                    'Tag','EngineCancelCalculation','ButtonPushedFcn',@(~,~)app.cancelActive(), ...
                    'Tooltip','Cancel the engine app calculations currently running or queued.');
                app.CancelButton.Layout.Column=2;

            end
            app.FigureListener = addlistener(fig,'ObjectBeingDestroyed',@(~,~)app.close());
        end

        function revision = run(app,name,compute,args,onComplete,onError,onProgress)
            if nargin<7, onProgress=[]; end
            if app.Closed, error('EngineTaskView:Closed','The engine window is closed.'); end
            if ~isa(compute,'function_handle') || ~iscell(args)
                error('EngineTaskView:Inputs','Supply a static compute function and an argument cell array.');
            end
            key = app.taskKey(name);
            if ~isprop(app,key)
                addprop(app,key);
                app.(key) = struct('Fcn',[],'CompleteFcn',[],'ProgressFcn',[], ...
                    'Future',[],'Queue',[],'Running',false,'StopRequested',false, ...
                    'Generation',0,'Revision',0,'Name',char(name));
                app.TaskNames{end+1} = key;
            else
                app.cancel(name);
            end
            task = app.(key);
            task.Fcn = compute;
            task.CompleteFcn = @(result,err,cancelled)app.deliver(key,result,err,cancelled,onComplete,onError);
            task.ProgressFcn = @(msg)app.showProgress(key,msg,onProgress);
            app.(key) = task;
            app.ProgressGrid.Visible = 'on';
            if isgraphics(app.BarGrid), app.BarGrid.Visible='on'; end
            app.StatusLabel.Text = [char(name) ': queued'];
            app.StatusLabel.Tooltip = app.StatusLabel.Text;
            app.ProgressLabel.Text = '...';
            app.setBar(0);
            app.Running = true;
            try
                app.startBackground(key,args{:});
                task = app.(key);
                task.Revision = task.Generation;
                app.(key) = task;
                revision = task.Revision;
            catch err
                task = app.(key);
                task.Running = false;
                app.(key) = task;
                app.refreshBusy();
                if ~isempty(onError), onError(err); else, rethrow(err); end
                revision = task.Generation;
            end
        end

        function cancel(app,name)
            key = app.taskKey(name);
            if ~isprop(app,key), return; end
            app.cancelBackground(key);
            task = app.(key);
            task.Generation = task.Generation+1;
            task.Revision = task.Generation;
            task.Future = []; task.Queue = [];
            app.(key) = task;
            app.refreshBusy();
        end

        function state = getState(app,name)
            key = app.taskKey(name);
            if isprop(app,key), state=app.(key); else, state=[]; end
        end

        function value = isRunning(app,name)
            key = app.taskKey(name);
            value = ~app.Closed && isprop(app,key) && app.(key).Running;
        end

        function close(app)
            if app.Closed, return; end
            app.Closed = true;
            app.cleanupBackground();
            app.Running = false;
            if isgraphics(app.ProgressGrid), app.ProgressGrid.Visible='off'; end
            if isgraphics(app.BarGrid), app.BarGrid.Visible='off'; end
        end

        function delete(app)
            app.close();
            if ~isempty(app.FigureListener), delete(app.FigureListener); end
            if isgraphics(app.ProgressGrid), delete(app.ProgressGrid); end
            if isgraphics(app.BarGrid), delete(app.BarGrid); end
        end
    end
    methods (Access=private)
        function cancelActive(app)
            for index=1:numel(app.TaskNames)
                key=app.TaskNames{index};
                task=app.(key);
                if ~task.Running, continue; end
                app.cancel(task.Name);
                err=MException('EngineTaskView:Cancelled','Calculation cancelled.');
                task.CompleteFcn([],err,false);
            end
        end

        function setBar(app,percentage)
            if isgraphics(app.ProgressFill)
                if percentage<=0
                    app.BarTrack.ColumnWidth={0,'1x'};
                elseif percentage>=100
                    app.BarTrack.ColumnWidth={'1x',0};
                else
                    app.BarTrack.ColumnWidth={sprintf('%gx',percentage), ...
                        sprintf('%gx',100-percentage)};
                end
                app.ProgressFill.UserData=percentage;
            end
        end

        function key = taskKey(~,name)
            key = ['Task_' matlab.lang.makeValidName(char(name))];
        end

        function showProgress(app,key,msg,callback)
            if app.Closed || ~isgraphics(app.ProgressGrid), return; end
            task = app.(key);
            text = task.Name;
            fraction = [];
            if isstruct(msg)
                if isfield(msg,'Message'), text=char(msg.Message); end
                if isfield(msg,'Fraction'), fraction=msg.Fraction; end
            elseif ischar(msg) || isstring(msg)
                text = char(msg);
            end
            app.StatusLabel.Text = text;
            app.StatusLabel.Tooltip = text;
            if isnumeric(fraction) && isscalar(fraction) && isfinite(fraction)
                percentage=round(100*max(0,min(1,fraction)));
                app.ProgressLabel.Text = sprintf('%d%%',percentage);
                app.setBar(percentage);
            else
                app.ProgressLabel.Text = '...';
                app.setBar(0);
            end
            if ~isempty(callback), callback(msg); end
        end

        function deliver(app,key,result,err,cancelled,onComplete,onError)
            if app.Closed, return; end
            app.refreshBusy();
            if cancelled, return; end
            if ~isempty(err)
                app.StatusLabel.Text = err.message;
                app.StatusLabel.Tooltip = err.message;
                if ~isempty(onError), onError(err); end
            elseif ~isempty(onComplete)
                onComplete(result);
            end
        end

        function refreshBusy(app)
            busy=false;
            for k=1:numel(app.TaskNames)
                task=app.(app.TaskNames{k});
                busy=busy || task.Running;
            end
            app.Running=busy;
            if isgraphics(app.ProgressGrid)
                app.ProgressGrid.Visible=matlab.lang.OnOffSwitchState(busy);
            end
            if isgraphics(app.BarGrid)
                app.BarGrid.Visible=matlab.lang.OnOffSwitchState(busy);
            end
        end

        function cleanupBackground(app)
            for k=1:numel(app.TaskNames)
                key=app.TaskNames{k};
                app.cancelBackground(key);
                task=app.(key);
                task.Generation=task.Generation+1;
                task.Revision=task.Generation;
                task.Future=[]; task.Queue=[];
                app.(key)=task;
            end
        end
function startBackground(app, taskName, varargin)
% startBackground  Launch a background task. Pass task arguments after the name.
%   app.startBackground('TaskName', arg1, arg2, ...)
    task = app.(taskName);
    if task.Running
        error('Background work is already running. Cancel it first.');
    end
    task.Running = true;
    task.StopRequested = false;
    task.Generation = task.Generation + 1;
    generation = task.Generation;
    nOut = max(0, nargout(task.Fcn));
    if ~isempty(task.ProgressFcn)
        task.Queue = parallel.pool.DataQueue;
        afterEach(task.Queue, @(d) app.safeProgress(taskName, d, generation));
        queue = task.Queue;
        sendProgress = @(data) send(queue, struct(Type="Progress", Data={data}));
        task.Future = parfeval(backgroundPool, task.Fcn, nOut, varargin{:}, sendProgress);
        afterAll(task.Future, @(~) send(queue, struct(Type="Finished")), 0, 'PassFuture', true);
    else
        task.Future = parfeval(backgroundPool, task.Fcn, nOut, varargin{:});
        afterAll(task.Future, @(f) app.handleBackgroundComplete(taskName, f, generation), 0, 'PassFuture', true);
    end
    app.(taskName) = task;
end


function cancelBackground(app, taskName)
% cancelBackground  Cancel a running background task (no-op if idle).
    task = app.(taskName);
    hadFuture = ~isempty(task.Future);
    task.StopRequested = true;
    task.Running = false;
    app.(taskName) = task;
    if hadFuture
        cancel(task.Future);
    end
end


function handleBackgroundComplete(app, taskName, future, generation)
% handleBackgroundComplete  Routes results/errors to the task's CompleteFcn.
    if ~isvalid(app); return; end
    task = app.(taskName);
    if generation ~= task.Generation; return; end
    task.Running = false;
    task.Future = [];
    task.Queue = [];
    app.(taskName) = task;
    wasCancelled = task.StopRequested || ...
        (~isempty(future.Error) && ...
         strcmp(future.Error.identifier, "parallel:fevalqueue:ExecutionCancelled"));
    try
        if wasCancelled
            task.CompleteFcn([], [], true);
        elseif ~isempty(future.Error)
            task.CompleteFcn([], future.Error, false);
        else
            nOut = max(0, nargout(task.Fcn));
            if nOut == 0
                task.CompleteFcn([], [], false);
            elseif nOut == 1
                task.CompleteFcn(fetchOutputs(future), [], false);
            else
                results = cell(1, nOut);
                [results{:}] = fetchOutputs(future);
                task.CompleteFcn(results, [], false);
            end
        end
    catch cbErr
        fprintf(2, 'Error in CompleteFcn for task ''%s'': %s\n', taskName, cbErr.getReport());
        if isvalid(app)
            uialert(app.UIFigure, cbErr.message, 'Background Task Error');
        end
    end
end


function safeProgress(app, taskName, msg, generation)
% safeProgress  Wraps progress callbacks so errors appear in Command Window.
    if ~isvalid(app); return; end
    task = app.(taskName);
    if generation ~= task.Generation; return; end
    if msg.Type == "Progress"
        if ~task.Running; return; end
        if isempty(task.ProgressFcn); return; end
        try
            task.ProgressFcn(msg.Data);
        catch bgErr
            fprintf(2, 'Progress callback error (disabling): %s\n', bgErr.getReport());
            task.ProgressFcn = [];
            app.(taskName) = task;
        end
    else
        app.handleBackgroundComplete(taskName, task.Future, generation);
    end
end


    end
end
