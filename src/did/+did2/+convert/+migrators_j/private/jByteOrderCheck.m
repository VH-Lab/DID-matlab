function jByteOrderCheck(preBody, owner, bodies)
%JBYTEORDERCHECK Check a migrated owner's sampled bodies for rule byte_order_multibyte, and count them.
%
%   jByteOrderCheck(PREBODY, OWNER, BODIES) runs
%   did2.build.checkByteOrderMultibyte(OWNER, BODIES) (it raises on a
%   violation, and v1_to_v2 quarantines the source as for any builder
%   refusal) and leaves one run note of kind 'byte_order' per sampled body of
%   OWNER it inspected, its DETAIL the body's outcome ('stated', 'gap_listed',
%   'single_byte_none', 'single_byte_stated', 'not_checked'), under PREBODY's
%   class and id. did2.convert.byteOrderCounts reads the notes, denominator
%   (the bodies inspected) first.
%
%   [an unstated byte order is a gap] (Decided by Jess Haley, 2026-12-28,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md); rule
%   `byte_order_multibyte` ([one consistency batch], Jess Haley, 2026-12-27).
r = did2.build.checkByteOrderMultibyte(owner, bodies);
cls = char(preBody.document_class.class_name);
id = char(did2.document.idOf(preBody));
for k = 1:numel(r.outcomes)
    did2.convert.reportNote('byte_order', cls, id, r.outcomes(k).outcome);
end
end
