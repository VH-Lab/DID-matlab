function tf = demoIsV2()
%DEMOISV2 True when the loaded schema holds a buildable V2 `demo` class.
%
%   TF = did2.unittest.helpers.demoIsV2() is true when the shared schema
%   cache has a `demo` class file that class_disposition_meta.json does not
%   list as retired: the demo migrators then fold a v1 demoNDI /
%   demoNDIMock into `demo`; otherwise they carry it whole as v1 ([demo
%   stays v1], Jess Haley, 2026-12-10, did-schema
%   did_v2_go_forward_class_audit.md; +migrators_j/private/jDemoCarried).

c = did2.schema.cache.shared();
tf = c.hasClass('demo');
if tf
    ix = did2.schema.retiredIndex();
    tf = ~(ix.present && ix.byName.isKey('demo'));
end
end
