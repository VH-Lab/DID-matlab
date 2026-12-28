function c = byteOrderCounts(n)
%BYTEORDERCOUNTS The run's count of sampled bodies checked for rule byte_order_multibyte.
%
%   C = did2.convert.byteOrderCounts(N) reads N, the
%   did2.convert.reportNote('collect') summary of kind 'byte_order' (one note
%   per sampled body a migrator checked with did2.build.checkByteOrderMultibyte,
%   through +migrators_j/private/jByteOrderCheck, its DETAIL the outcome), and
%   returns, DENOMINATOR FIRST:
%     C.bodies_checked      the bodies checked (N.count)
%     C.stated              multi-byte bodies that give their byte order
%     C.gap_listed          multi-byte bodies whose source states none, with
%                           `byte_order` listed as a gap of the body in the
%                           run's migration report ([an unstated byte order is
%                           a gap])
%     C.single_byte_none    one-byte bodies with no byte order (as the field
%                           asks)
%     C.single_byte_stated  one-byte bodies that give one (refused once the
%                           schema declares the rule; counted before that)
%     C.not_checked         bodies of an owner with no, or an unknown,
%                           data_type
%     C.no_detail, C.unread notes with no DETAIL, or one that is none of the
%                           above (none is written; counted so the parts sum
%                           to the whole)
%     C.by_class            N.by_class
%
%   [an unstated byte order is a gap] (Decided by Jess Haley, 2026-12-28,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md): multi-byte data
%   whose source never states its byte order leaves `byte_order` out and
%   lists it as a gap in the migration report; the rule accepts a listed gap.
%
%   See also did2.build.checkByteOrderMultibyte, did2.convert.reportNote.

arguments
    n (1,1) struct
end
det = reshape(cellstr(n.distinct_details), 1, []);
cnt = reshape(double(n.distinct_detail_counts), 1, []);
known = {'stated', 'gap_listed', 'single_byte_none', 'single_byte_stated', 'not_checked'};
c = struct();
c.bodies_checked = double(n.count);
for k = 1:numel(known)
    c.(known{k}) = sum(cnt(strcmp(det, known{k})));
end
c.no_detail = c.bodies_checked - sum(cnt);
c.unread = sum(cnt(~ismember(det, known)));
c.by_class = n.by_class;
end
