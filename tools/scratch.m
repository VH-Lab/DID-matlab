%SCRATCH Ad-hoc MATLAB probe, run by .github/workflows/matlab-scratch.yml.
%
%   PROBE 14: WHAT [session membership is stated, not stored] NEEDS, PER
%   CORPUS (did-schema #414, part C of the switch; measurement only, writes
%   nothing). For each corpus the generic stage's final documents
%   (did2.convert.v1_to_v2 and its batch passes, as testCorpus* runs them;
%   NDI's second pass is NOT run here) are counted:
%     - interactions (chain holds `interaction`): with a time_reference_id
%       edge, with an inline `time_reference`, with neither (by class);
%     - assertions;
%     - entities, by type, and those no interaction names by any edge
%       ([an entity no interaction names is carried for mapping]), with the
%       assertions about them;
%     - every other v2 document by class (they "follow their links").
%   Probe 13 (the old octave fwhh) is in git history.

res = runtests('probe14Test');
disp(table(res));
