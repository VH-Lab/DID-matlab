function [node, kind] = eyeOpeningTerm(v1Node)
%EYEOPENINGTERM The eye-opening treatment term a v1 treatment node names.
%
%   [NODE, KIND] = did2.convert.eyeOpeningTerm(V1NODE). NODE is the term's
%   current node ('' when V1NODE names no eye-opening term); KIND is 'natural'
%   or 'premature' ('' when none).
%
%   Decided by Jess Haley, 2026-12-16 [eye opening is timed] (did-schema
%   did_v2_go_forward_class_audit.md): "a natural eye opening is a timed
%   observation of the animal; a premature eye opening is a timed manipulation
%   of the animal; ... the four terms are registered and the old ids read as
%   their new ones". The four terms (empty-ontology `empty-edit.owl`, each a
%   subclass of EMPTY:0000189 "treatment"):
%
%     EMPTY:0000195  treatment: left eye premature eye opening   (was EMPTY:10000006)
%     EMPTY:0000196  treatment: right eye premature eye opening  (was EMPTY:10000007)
%     EMPTY:0000197  treatment: natural left eye opening         (was EMPTY:10000008)
%     EMPTY:0000198  treatment: natural right eye opening        (was EMPTY:10000009)
%
%   The old ids are the ones the ontology's rdfs:comment on each term records
%   ("added in empty-ontology 03754d2 ... as EMPTY_10000008"); 20211116 writes
%   EMPTY:10000008 / EMPTY:10000009. The prefix and the id are compared
%   ignoring case and edge blanks; the underscore spelling (EMPTY_0000197) is
%   read too.
%
%   See also did2.convert.migrators_j.treatment, did2.convert.roundtrip.treatment.

node = '';
kind = '';
if ~(ischar(v1Node) || isstring(v1Node))
    return;
end
s = upper(strtrim(char(v1Node)));
s = regexprep(s, '^EMPTY_', 'EMPTY:');
table = { ...
    'EMPTY:0000195', 'EMPTY:10000006', 'premature'; ...
    'EMPTY:0000196', 'EMPTY:10000007', 'premature'; ...
    'EMPTY:0000197', 'EMPTY:10000008', 'natural'; ...
    'EMPTY:0000198', 'EMPTY:10000009', 'natural'};
hit = find(strcmp(table(:, 1), s) | strcmp(table(:, 2), s), 1);
if isempty(hit)
    return;
end
node = table{hit, 1};
kind = table{hit, 3};
end
