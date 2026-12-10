function id = rigStatementId(anchorId, role)
%RIGSTATEMENTID The id of a rig statement that succeeds no v1 id of its own.
%
%   ID = did2.convert.rigStatementId(ANCHORID, ROLE) is derived from the
%   content (ANCHORID, ROLE) (did2.convert.contentId), so the migration and
%   its round trip compute the same id: ANCHORID is the v1 id of the document
%   the statement comes from (a filenavigator for the probe-map statements, a
%   daqmetadatareader for its file format, a daqsystem for the equipment type,
%   a daqreader for the 'read by' relation), ROLE a field name of
%   did2.convert.rigStatementTerms().variables (or 'read_by').
%
%   [DAQ setup is statements about the rig] (Jess Haley, 2026-12-10): the v1
%   filenavigator, daqreader and daqmetadatareader ids go to the assertions
%   that replace them; the other statements of the rig take ids derived here
%   ([ids from content when v1 states none] practice).
id = did2.convert.contentId(['rig statement ' char(role)], ...
    struct('of', char(anchorId), 'role', char(role)));
end
