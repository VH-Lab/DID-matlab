function carried = jRawCarry(className, preBody, collision, unplaced, row, valueReasons)
%JRAWCARRY Note the carry of a raw v1 document whose fields its migrator
%   cannot all account for (jRawAccount), and say whether it is carried.
%
%   CARRIED = jRawCarry(CLASSNAME, PREBODY, COLLISION, UNPLACED) writes ONE
%   `carried_as_v1` note for the v1 document PREBODY and returns true when
%   COLLISION or UNPLACED is not empty; false (and no note) otherwise. The
%   caller then returns {PREBODY}: the carry is the untouched v1 source
%   ([migrators read raw v1]).
%
%     COLLISION  a rename-era clash (what universalRenames would have
%                discarded: a depends_on `version` or second id, a camelCase /
%                snake_case twin holding a different value): a field outside
%                the template, carry-100 like UNPLACED (Decided by Jess Haley,
%                2026-11-01 [rename clashes are malformed], did-schema
%                did_v2_go_forward_class_audit.md); listed first
%     UNPLACED   a v1 field, block or edge no part of the migrator reads
%                (outside the class's NDI template), which the renamed path
%                dropped without a word: carry-100 (below); the note names the
%                paths.
%
%   CARRIED = jRawCarry(..., ROW) names the register row for UNPLACED; the
%   only row is 'carry-100', the default: Decided by Jess Haley, 2026-10-27
%   [fields outside the template are malformed] (did-schema
%   V_eta_go_forward_class_audit.md, carry-100): a field, block or edge
%   outside the class's NDI template, which the migrator therefore does not
%   read, carries the whole document under one generic row.
%
%   CARRIED = jRawCarry(..., ROW, VALUEREASONS) also carries for VALUEREASONS
%   (a cellstr): a field the template DOES define whose value the migrator
%   cannot place or would rewrite (an ndim other than the writer's, a unit no
%   term is known for, a fractional cluster index). Those are not malformed by
%   that decision; the note lists them after the row's, or alone. A caller
%   whose reasons DO have a row writes the tag before each item itself:
%   '[carry-120] <path> (why)' for a value no NDI writer produces (Decided by
%   Jess Haley, 2026-10-27 [values no writer produces are malformed], did-schema
%   V_eta_go_forward_class_audit.md: kilosort_clusters / kiasort_clusters,
%   probe_geometry.ndim, electrode_offset_voltage.temperature, measurement with
%   no statement, stimulus_bath); an item with no tag still has no register
%   row (a question for the team). jCalculation passes
%   '[carry-056] <path>' (a field the template defines, which the writer
%   writes, with no V2 home yet) and '[carry-016] <path>' (Decided by Jess
%   Haley, 2026-10-27 [tuning stray fields are malformed]).
%
%   See also jRawAccount.

if nargin < 5 || isempty(row)
    row = 'carry-100';
end
if nargin < 6
    valueReasons = {};
end
if ~strcmp(row, 'carry-100')
    error('did2:convert:jRawCarry:unknownRow', ...
        'jRawCarry cites carry-100 for a field outside the template; "%s" is not a row it knows.', row);
end
carried = ~isempty(collision) || ~isempty(unplaced) || ~isempty(valueReasons);
if ~carried
    return;
end
b = did2.convert.v1read.readBase(preBody);
id = b.id;
if ~ischar(id); id = ''; end
% [rename clashes are malformed]: a clash is a field outside the template
unplaced = [reshape(collision, 1, []), reshape(unplaced, 1, [])];
rest = '';
if ~isempty(valueReasons)
    rest = ['unplaced: ' strjoin(valueReasons, ', ')];
end
if ~isempty(unplaced)
    if ~isempty(rest)
        rest = ['; ' rest];
    end
    % carry-register: carry-100; carry-016 carry-056 carry-195 via jCalculation.m (its
    %   VALUEREASONS carry their tags); carry-187 via jTuningCurve.m; carry-120 via ../kilosort_clusters.m
    %   (and the other VALUEREASONS callers that tag it); carry-155 via
    %   ../probe_geometry.m; carry-106 carry-171 via ../spikewaves.m; none for
    %   an untagged VALUEREASONS item
    did2.convert.reportNote('carried_as_v1', className, id, ...
        ['[carry-100] malformed: outside the NDI template, unplaced: ' ...
        strjoin(unplaced, ', ') rest]);
    return;
end
% carry-register: carry-016 carry-056 carry-100 carry-195 via jCalculation.m (its
%   VALUEREASONS carry their tags: carry-100 for input edges whose names do
%   not rebuild); carry-187 via jTuningCurve.m; carry-120 via ../kilosort_clusters.m (and other callers);
%   carry-155 via ../probe_geometry.m; carry-106 carry-171 via
%   ../spikewaves.m; none for an untagged item (no row yet)
did2.convert.reportNote('carried_as_v1', className, id, rest);
end
