function tf = jNamesRunEnvironment(preBody)
%JNAMESRUNENVIRONMENT Does the v1 `app` block name the OS or interpreter?
%   TF = jNamesRunEnvironment(PREBODY) is true when PREBODY's `app` block
%   states any of os, os_version, interpreter, interpreter_version. Such a
%   settings document is carried whole as v1 by jMethodParameters
%   ([small unread settings] (1), Jess Haley, 2026-10-26; carry-002 to
%   carry-005), so a migrator's own carry checks give way to that one: the
%   note cites the row every writer document is carried by.
tf = false;
if ~isfield(preBody, 'app') || ~isstruct(preBody.app) || ~isscalar(preBody.app)
    return;
end
for f = {'os', 'os_version', 'interpreter', 'interpreter_version'}
    if ~isempty(jGetChar(preBody.app, f{1}))
        tf = true;
        return;
    end
end
end
