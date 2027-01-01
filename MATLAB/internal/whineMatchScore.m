function [score,terms]=whineMatchScore(ref,candidate,mixRef,mix)
% A candidate-only error can reward throwing away real high frequencies.
% Measure both the isolated track and the complete original recording.
forward=peakDistance(ref,candidate);
reverse=peakDistance(candidate,ref);
weight=sqrt(ref.frameWeight);weight=weight/max(sum(weight),eps);
terms=struct;
terms.bandShape=sum(weight.*mean(min(24,abs(ref.relativeDB-candidate.relativeDB)),1));
terms.envelope=sum(weight.*min(24,abs(ref.levelDB-candidate.levelDB)));
terms.pitch=forward(1);
terms.amplitude=forward(2);
terms.missing=forward(3);
terms.extra=reverse(3);
terms.texture=20*sum(weight.*abs(ref.tonality-candidate.tonality));
terms.shift=mean(abs(ref.dips-candidate.dips))/.02;
terms.balance=abs(mixRef.balanceDB-mix.balanceDB);
terms.original=mean(min(24,abs(mixRef.relativeDB-mix.relativeDB)),'all');
weights=[.16 .10 .09 .08 .06 .06 .07 .07 .12 .19];
score=weights*cell2mat(struct2cell(terms));
end

function distance=peakDistance(a,b)
% Match prominent partials in each 20 ms step. Count unmatched energy
% in both directions so inventing new tones incurs a cost too.
f=permute(b.peakHz,[3 2 1]);
delta=abs(12*log2(a.peakHz./f));
inactive=permute(b.peakWeight,[3 2 1])<.003;
delta=delta+24*inactive;
[semitones,ix]=min(delta,[],3);
index=ix+size(b.peakHz,1)*(0:size(ix,2)-1);
difference=abs(a.peakDB-b.peakDB(index));
w=a.peakWeight.*sqrt(a.frameWeight);
w(a.peakWeight<.003)=0;
w=w/max(sum(w,'all'),eps);
distance=[sum(w.*min(12,semitones),'all');sum(w.*min(18,difference),'all'); ...
    10*sum(w.*(semitones>1),'all')];
end
