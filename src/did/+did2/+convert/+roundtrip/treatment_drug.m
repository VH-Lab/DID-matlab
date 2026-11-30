function [v1, spec] = treatment_drug(bodies)
%TREATMENT_DRUG Rebuild a v1 `treatment_drug` from what
%   did2.convert.migrators_j.treatment_drug emitted when it CONVERTED it: an
%   immersion (bath) or a dose (an UBERON site), with its chemicals,
%   formulation, anchor and, for a dose, the site observation.
%
%   [V1, SPEC] = did2.convert.roundtrip.treatment_drug(BODIES). V1 is the
%   treatment_drug in NDI's v1 shape (treatment/treatment_drug.json + base.json
%   at the locked NDI-matlab `main`, 3cb19a8):
%
%     base.id, session_id, datestamp   the manipulation (rebuildBase)
%     depends_on(1) subject_id         the manipulation's `entity_id`, or the
%                                     `part_of` parent of the region part it names
%     treatment_drug.mixture_table     one row per chemical (treatmentRows),
%                                      each unit through the bath unit table
%                                      reversed (v1Units: [treatment units
%                                      corrected like baths], Jess Haley,
%                                      2026-11-30), compared row by row
%                                      (sameMixture, units through the table)
%     treatment_drug.location_ontologyNode, location_ontologyName,
%     location_name                    a dose: the site observation's term;
%                                      an immersion: the bath (SPEC). The
%                                      template's and the writer's spellings
%                                      of the node are one field ([treatment
%                                      location name is the node], Jess Haley,
%                                      2026-10-27): written under both,
%                                      SPEC.twins
%     treatment_drug.administration_onset_time
%                                      the absolute anchor's source text
%     treatment_drug.administration_offset_time
%                                      the absolute anchor's `value.end`
%                                      source text
%     treatment_drug.administration_duration
%                                      the absolute anchor's
%                                      `value.duration.source_value` (days)
%   [drug end and duration on the anchor] (Jess Haley, 2026-10-27, did-schema
%   V_eta_go_forward_class_audit.md). A document with an offset or duration
%   but no onset, or whose UTC times disagree, is carried whole as v1 and never
%   reaches this inverse ([drug end without start needs mapping], [drug times
%   that disagree need mapping], Jess Haley, 2026-10-29).
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.treatment_drug.

arguments
    bodies cell
end

spec = emptySpec();
v1 = struct();
p = treatmentParts(bodies);
spec.unplaced = p.unplaced;
if isempty(p.manip)
    return;
end
[base, ~] = rebuildBase(p.manip);

block = struct('mixture_table', mixtureText(v1Units(treatmentRows(p))));
if ~isempty(p.site)
    [block.location_ontologyNode, block.location_name] = ...
        termParts(getIn(p.site, 'term', 'value'));
    block.location_ontologyName = block.location_ontologyNode;
    % [term names compare by node] (Jess Haley, 2026-10-29, did-schema
    % V_eta_go_forward_class_audit.md)
    spec = nameByNode(spec, 'treatment_drug.location_name', block.location_ontologyNode);
elseif strcmp(p.kind, 'formulation')
    spec = bathEquivalents(spec, 'treatment_drug.location_ontologyNode', ...
        'treatment_drug.location_name');
    spec = bathEquivalents(spec, 'treatment_drug.location_ontologyName', '');
end
% [treatment location name is the node] (Decided by Jess Haley, 2026-10-27):
% the template's location_ontologyNode and the writer's location_ontologyName
% are one field, written under both spellings here (spec.twins)
spec.twins = struct('paths', {{'treatment_drug.location_ontologyNode', ...
    'treatment_drug.location_ontologyName'}}, 'why', ['one field, two v1 ' ...
    'spellings ([treatment location name is the node])']);
onset = anchorOnset(p.anchor);
if ~isempty(onset)
    block.administration_onset_time = onset;
    % [drug end and duration on the anchor] (Jess Haley, 2026-10-27): the
    % anchor's end and duration are the v1 offset time and duration
    [stop, ok] = getIn(p.anchor, 'absolute_time_reference', 'value', 'end', 'source_value');
    if ok && (ischar(stop) || (isstring(stop) && isscalar(stop))) && ~isempty(stop)
        block.administration_offset_time = char(stop);
    end
    % source_numeric (a duration is a `time` value; [numeric shape details]
    % (2), Jess Haley, 2026-11-17; cellSource refuses an old source_value)
    [d, ok] = cellSource(getIn(p.anchor, 'absolute_time_reference', 'value', 'duration'));
    if ok && isnumeric(d) && isscalar(d)
        block.administration_duration = d;
    end
end

v1.document_class = struct('class_name', 'treatment_drug');
v1.depends_on = struct('name', 'subject_id', 'value', p.subject);
v1.base = struct('id', base.id, 'session_id', base.session_id, ...
    'datestamp', base.datestamp);
v1.treatment_drug = block;

spec.same(end+1) = struct('path', 'treatment_drug.mixture_table', ...
    'fn', @(a, b) sameMixture(a, b, true), 'why', ['the same rows in another ' ...
    'layout ([spelling is notation]); a row''s unit compared through the ' ...
    'bath unit table ([treatment units corrected like baths], Jess Haley, ' ...
    '2026-11-30)']);
spec.same(end+1) = struct('path', 'treatment_drug.location_ontologyNode', ...
    'fn', @(a, b) sameCurie(a, b), 'why', ['the site node in the registry''s ' ...
    'spelling ([spelling is notation]; V_eta_prefix_spelling_plan.md)']);
spec.same(end+1) = struct('path', 'treatment_drug.location_ontologyName', ...
    'fn', @(a, b) sameCurie(a, b), 'why', ['the site node in the registry''s ' ...
    'spelling ([spelling is notation]); the writer''s spelling of the field ' ...
    '([treatment location name is the node])']);
end

function rows = v1Units(rows)
% [treatment units corrected like baths] (Decided by Jess Haley, 2026-11-30,
% did-schema did_v2_go_forward_class_audit.md): the bath unit table reversed,
% so a row written as om:molar "molar" or UO:0000196 "pH" names v1's
% OM:MolarVolumeUnit "Molar" or OM:Acidity "pH" again; any other unit as
% written. The chemicals are not corrected for a treatment, so they are not
% reversed.
for k = 1:numel(rows)
    if ~isempty(rows(k).unode)
        u = did2.convert.bathTermCorrections('v1unit', rows(k).unode, rows(k).uname);
        rows(k).unode = u.node;
        rows(k).uname = u.name;
    end
end
end
