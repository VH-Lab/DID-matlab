function varargout = tuningLabelNote(direction, varargin)
%TUNINGLABELNOTE The v1 display label of a tuning curve, carried in the migration report.
%
%   did2.convert.tuningLabelNote('carry', DOCID, LABEL)
%   [LABEL, HAS] = did2.convert.tuningLabelNote('carried', DOCID)
%
%   [tuning axes named from the varied property] (Decided by Jess Haley,
%   2026-11-12, did-schema docs/plans/did_v2_go_forward_class_audit.md): a
%   migrated tuning curve's axis is named from its v1 `independent_parameter`
%   through the registered terms, not from `independent_variable_label`.
%   [notes are not storage] (Decided by Jess Haley, 2026-12-11, the same
%   document) amends where the label text goes: "no code writes data into
%   `statement.notes` or parses it back; the v1 tuning label goes to the
%   migration report's `carried_fields`".
%
%   'carry' lists LABEL (the v1 value as read: text, or a cell of text) as a
%   carried field of the migrated curve DOCID (v1 class
%   `stimulus_tuningcurve`, field `independent_variable_label`, register row
%   carry-207, did2.convert.migrationReport('carriedField', ...)). An empty
%   LABEL lists nothing, and removes a label carried for DOCID earlier in the
%   run (the latest migration of an id is the one reported). The migrator (jTuningCurve via jCalculation) carries
%   it only when the label is not already restated by the axis terms
%   ([display label compared loosely], 2026-11-10: case and '_' versus space
%   aside).
%
%   'carried' reads it back from the run's report (LABEL [] and HAS false
%   when the report lists none for DOCID); the round trip
%   (+roundtrip/private/rawCurveBlock.m) reads it.
%
%   Nothing writes the label into a curve's notes ('write' is gone since
%   DID-matlab 393425b5), and nothing reads it back from them ('read' is
%   gone): no code parses data out of `notes` ([notes are not storage]).

switch direction
    case 'carry'
        docId = textOf(varargin{1});
        label = varargin{2};
        if isempty(label)
            % none to carry: the run's report keeps no label for DOCID (one a
            % migration of the same id carried earlier in the run is removed)
            did2.convert.migrationReport('placedField', docId, 'independent_variable_label');
            return;
        end
        % carry-register: carry-207
        did2.convert.migrationReport('carriedField', docId, 'stimulus_tuningcurve', ...
            'independent_variable_label', label, '[carry-207]', ...
            ['the v1 display label of the varied property, which the axis terms ' ...
            'do not restate ([tuning axes named from the varied property], ' ...
            '[notes are not storage])']);
    case 'carried'
        label = [];
        has = false;
        f = did2.convert.migrationReport('carriedFields', textOf(varargin{1}));
        if ~isempty(f)
            hit = find(strcmp({f.field}, 'independent_variable_label'), 1);
            if ~isempty(hit)
                label = f(hit).value;
                has = true;
            end
        end
        varargout = {label, has};
    otherwise
        error('did2:convert:tuningLabelNote:direction', ...
            ['direction must be ''carry'' or ''carried'', not ''%s'' ' ...
            '(''write'' and ''read'' are gone: [notes are not storage]).'], char(direction));
end
end

function t = textOf(x)
t = '';
if isstring(x) && isscalar(x); x = char(x); end
if ischar(x); t = x; end
end
