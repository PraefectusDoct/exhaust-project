classdef EngineLiveSpectrumGroup < handle
    %ENGINELIVESPECTRUMGROUP Update independent sidebar displays together.
    properties (Access=private)
        Displays
    end
    methods
        function app=EngineLiveSpectrumGroup(displays)
            app.Displays=displays;
        end
        function attach(app,player,samples,fs,label)
            for k=1:numel(app.Displays)
                app.Displays{k}.attach(player,samples,fs,label);
            end
        end
        function close(app)
            for k=1:numel(app.Displays)
                app.Displays{k}.close();
            end
        end
    end
end
