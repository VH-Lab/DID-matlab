function tf = isDerivedResponse(body)
%ISDERIVEDRESPONSE Is BODY a migrated stimulus response that is derived from
%   other responses (a v1 'mean+F1' response), not measured from the data?
%
%   TF = did2.convert.isDerivedResponse(BODY) is true for a `calculation`
%   with the harmonic_component value kind whose value states no
%   `harmonic`: did2.convert.migrators_j.stimulus_response_scalar writes a
%   harmonic on every response it converts except a 'mean+F1' one, which is
%   not one harmonic ([mean+F1 is derived from mean and F1], Decided by Jess
%   Haley, 2026-12-01, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#437). Its inputs name the mean and F1
%   responses it is computed from. The batch pass
%   did2.convert.resolveResponseParameters gives it no spike-times input and
%   leaves it out of the checks of its parameters document (freq_response,
%   isspike), which are about the F1 response that document was made for;
%   the round trips do the same.

tf = false;
if ~isstruct(body) || ~isscalar(body)
    return;
end
[dir, kind] = did2.convert.statementKind(body);
if ~(strcmp(dir, 'calculation') && strcmp(kind, 'harmonic_component'))
    return;
end
v = [];
if ~isfield(body, 'base') && isfield(body, 'id')
    % a FLAT document (did-schema #414): the kind cell, named for its kind
    % ([a quantity cell is named for its kind], Jess Haley, 2026-12-02),
    % read through valueCellIn
    if ~isempty(did2.document.blockOf(body, 'harmonic_component'))
        v = did2.schema.cache.shared().valueCellIn(body);
    end
elseif isfield(body, 'harmonic_component') && isstruct(body.harmonic_component) ...
        && isscalar(body.harmonic_component) && isfield(body.harmonic_component, 'value')
    v = body.harmonic_component.value;
end
tf = isstruct(v) && isscalar(v) && ~(isfield(v, 'harmonic') && ~isempty(v.harmonic));
end
