function carried = jDemoCarried(preBody, sourceClass)
%JDEMOCARRIED Carry a v1 demo document whole as v1 where V2 has no `demo`.
%
%   CARRIED = jDemoCarried(PREBODY, SOURCECLASS) is true, and records the
%   `carried_as_v1` note citing the carry register row, when the loaded
%   schema holds no buildable V2 `demo` class: no `demo` class file, or
%   `demo` listed as retired in class_disposition_meta.json. The caller
%   then returns {PREBODY} unchanged. False, and nothing recorded, when the
%   schema holds `demo`: the fold (jDemoFold) runs exactly as before.
%   SOURCECLASS is 'demo_ndi' or 'demo_ndi_mock'.
%
%   Decided by Jess Haley, 2026-12-10 [demo stays v1] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): a v1 `demo` (`demoNDI`)
%   document is carried whole as v1 in every V2 session, NDI's example
%   calculator keeps reading and writing it as v1, and the V2 `demo` class
%   retires (supersedes [demo takes a number value kind]). The register rows
%   are carry-207 (`demoNDI`) and carry-208 (`demoNDIMock`, which IS-A
%   demoNDI and folded into the same class). Asked of the schema, as
%   did2.convert.acquisitionConfigurationClass asks for a renamed class, so
%   one code base migrates correctly against did-schema `main` (which still
%   holds `demo`: the fold) and against the schema that retires it (the
%   carry).

arguments
    preBody (1,1) struct
    sourceClass (1,:) char
end

carried = false;
c = did2.schema.cache.shared();
if c.hasClass('demo')
    ix = did2.schema.retiredIndex();
    if ~(ix.present && ix.byName.isKey('demo'))
        return;
    end
end
carried = true;
b = did2.convert.v1read.readBase(preBody);
id = b.id;
if ~ischar(id); id = ''; end
if strcmp(sourceClass, 'demo_ndi_mock')
    % carry-register: carry-208
    did2.convert.reportNote('carried_as_v1', sourceClass, id, ...
        ['[carry-208] not_modelled: NDI self-test data, carried whole as v1; ' ...
         'the V2 `demo` class is retired ([demo stays v1])']);
else
    % carry-register: carry-207
    did2.convert.reportNote('carried_as_v1', sourceClass, id, ...
        ['[carry-207] not_modelled: NDI self-test data, carried whole as v1; ' ...
         'the V2 `demo` class is retired ([demo stays v1])']);
end
end
