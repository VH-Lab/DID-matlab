function tf = jPyraviewConversionOn()
%JPYRAVIEWCONVERSIONON True when the pyraview conversion switch is on.
%
%   TF = jPyraviewConversionOn() reads the environment variable
%   DID_CONVERT_PYRAVIEW. Decided by Jess Haley, 2026-12-07 [pyraview
%   conversion kept behind a switch] (did-schema
%   did_v2_go_forward_class_audit.md): +migrators_j/pyraview.m keeps its
%   conversion behind a switch that is OFF in normal runs, where a pyraview is
%   carried whole as v1 ([pyraview carried until a dataset has its recording],
%   carry-198); the tests that cover the conversion turn it on
%   (did2.unittest.helpers.pyraviewConversion).
%
%   The rule is did2.schema.cache.envFlag's (a private method there), the
%   reader of the default-off switch DID_ENFORCE_BINDING_CONFORMANCE: '1',
%   'true', 'yes' or 'on' (any case, edge blanks aside) is ON; unset, empty
%   and anything else, a typo included, is OFF. A switch that arms itself on a
%   typo is worse than one that stays off.
%
%   An environment variable, not a v1_to_v2 option: a pyraview that names an
%   epoch is migrated again by did2.convert.epochMint's own v1_to_v2 call
%   (resolveDeferredPyraviews), and the tests call the migrator directly too,
%   so a switch passed to one v1_to_v2 call would not reach every run of it.
%
%   See also did2.convert.migrators_j.pyraview.

tf = any(strcmpi(strtrim(getenv('DID_CONVERT_PYRAVIEW')), {'1', 'true', 'yes', 'on'}));
end
