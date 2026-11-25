function folder = engineAudioFolder()
%ENGINEAUDIOFOLDER Locate the bundled recordings from the app source.
folder = fullfile(fileparts(fileparts(mfilename('fullpath'))),'audio');
end
