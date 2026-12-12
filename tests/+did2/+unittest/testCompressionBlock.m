function tests = testCompressionBlock
%TESTCOMPRESSIONBLOCK A body's `compression`: a codec name, or the {term,
%   parameters} block, read in both shapes and written in the one the schema
%   declares.
%
%   [compression block and empty levels] (1) (Decided by Jess Haley,
%   2026-10-26, did-schema V_eta_go_forward_class_audit.md; did-schema issue
%   #137): `data_body.compression`, a `char` holding a codec name, becomes a
%   {term, parameters} block, the shape `method` uses -- the codec as a term,
%   its settings as parameters. Siblings first (did-schema CLAUDE.md section
%   3, rule 2): readers here accept both shapes (did2.build.compressionCodec),
%   and writers write the block only once the loaded schema declares it
%   (did2.build.compressionBlockDeclared; did2.build.compression).
%
%   The char tests run on the loaded schema while it types `compression` as
%   char; the block tests run on a copy that declares the block
%   (did2.unittest.helpers.compressionBlockSchema), or on the loaded schema
%   once did-schema declares it.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   CI is the first place these run.
%
%   Run with:  results = runtests('did2.unittest.testCompressionBlock');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping compression block tests');
% made-up ids and unregistered codec terms: the builder's mechanics are tested
% here, not the term registry (testBuildTermRegistry tests that)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
cache = did2.schema.cache.shared();
if ~cache.hasClass('opaque_body') || ~cache.hasClass('sampled_body')
    assumeFail(testCase, sprintf('the loaded schema (%s) has no body classes', cache.schemaPath));
end
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== reading: both shapes ================================

function testTheReaderReadsACodecName(testCase)
[c, s] = did2.build.compressionCodec('gzip');
verifyEqual(testCase, c, 'gzip');
verifyEmpty(testCase, fieldnames(s));
[c, s] = did2.build.compressionCodec('');
verifyEqual(testCase, c, '');
verifyEmpty(testCase, fieldnames(s));
[c, ~] = did2.build.compressionCodec([]);
verifyEqual(testCase, c, '');
end

function testTheReaderReadsABlock(testCase)
% written by hand, as a stored V_eta document holds it: no schema needed
blk = struct('term', struct('node', '', 'name', 'Blosc'), 'parameters', {{ ...
    struct('variable', struct('node', '', 'name', 'inner compressor'), 'text', 'zstd'), ...
    struct('variable', struct('node', '', 'name', 'compression level'), 'count', 5), ...
    struct('variable', struct('node', '', 'name', 'shuffle'), 'count', 1), ...
    struct('variable', struct('node', '', 'name', 'block size'), 'count', 0)}});
[c, s] = did2.build.compressionCodec(blk);
verifyEqual(testCase, c, 'blosc-zstd', 'Blosc with inner compressor zstd is v1''s blosc-zstd');
verifyEqual(testCase, fieldnames(s)', {'cname', 'clevel', 'shuffle', 'blocksize'});
verifyEqual(testCase, jsonencode(s), '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}', ...
    'the settings read back as NDI makePyramid.m codecParamsJSON writes them');
[c, s] = did2.build.compressionCodec(struct('term', struct('node', '', 'name', 'gzip')));
verifyEqual(testCase, c, 'gzip');
verifyEmpty(testCase, fieldnames(s));
% a term the table does not know reads as its own name
[c, ~] = did2.build.compressionCodec(struct('term', struct('node', '', 'name', 'bzip2')));
verifyEqual(testCase, c, 'bzip2');end

function testTheReaderReadsTheApprovedSettingNames(testCase)
% the variables named by the approved labels ([compression term definitions
% approved], Jess Haley, 2026-11-01), as registered terms with their nodes;
% the block above uses the names written before (shuffle, block size), which
% still read back
blk = struct('term', struct('node', 'EMPTY:0000426', 'name', 'Blosc'), 'parameters', {{ ...
    struct('variable', struct('node', 'EMPTY:0000430', 'name', 'inner compressor'), ...
        'term', struct('node', 'wikidata:Q26737171', 'name', 'Zstandard')), ...
    struct('variable', struct('node', 'EMPTY:0000427', 'name', 'compression level'), 'count', 5), ...
    struct('variable', struct('node', 'EMPTY:0000429', 'name', 'shuffle filter'), 'count', 1), ...
    struct('variable', struct('node', 'EMPTY:0000428', 'name', 'compression block size'), 'count', 0)}});
[c, s] = did2.build.compressionCodec(blk);
verifyEqual(testCase, c, 'blosc-zstd');
verifyEqual(testCase, jsonencode(s), '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}');
end

function testTheReaderReadsANumericSettingAndRefusesTheOldShape(testCase)
% a setting that is not a whole number: flat `numeric` ([one shape for
% measured numbers], Jess Haley, 2026-11-17); the old `quantity.value` is
% refused ([no migrated database is kept], Jess Haley, 2026-11-19).
% Written by hand, as a stored document holds it.
oldItem = struct('variable', struct('node', '', 'name', 'ratio'), ...
    'quantity', struct('value', 0.25));
newItem = struct('variable', struct('node', '', 'name', 'ratio'), 'numeric', 0.25);
blk = struct('term', struct('node', '', 'name', 'gzip'), 'parameters', {{newItem}});
[c, s] = did2.build.compressionCodec(blk);
verifyEqual(testCase, c, 'gzip', 'new shape');
verifyTrue(testCase, isfield(s, 'ratio'), 'new shape: the setting is read');
if isfield(s, 'ratio')
    verifyEqual(testCase, s.ratio, 0.25, 'new shape');
end
blk = struct('term', struct('node', '', 'name', 'gzip'), 'parameters', {{oldItem}});
verifyError(testCase, @() did2.build.compressionCodec(blk), ...
    'did2:read:oldNumericShapeReMigrate', 'old shape');
end

function testABuiltNumericSettingReadsBackInTheNewShape(testCase)
% what did2.build.compression writes for a number that is not whole reads
% back through did2.build.compressionCodec in the new numeric shape; in the
% old one it is refused (did-schema did_v2_numeric_shape_plan.md section 9
% step 4, [no migrated database is kept], Jess Haley, 2026-11-19)
did2.unittest.helpers.compressionBlockSchema(testCase);
prevShape = did2.build.numericShape('');
testCase.addTeardown(@() did2.build.numericShape(prevShape));
did2.build.numericShape('new');
c = did2.build.compression('gzip', 'Settings', struct('ratio', 0.25));
p = c.parameters;
if iscell(p); p = p{1}; end
verifyTrue(testCase, isfield(p, 'numeric') && ~isfield(p, 'quantity'), ...
    'the new shape writes the flat numeric');
[codec, s] = did2.build.compressionCodec(c);
verifyEqual(testCase, codec, 'gzip');
verifyTrue(testCase, isfield(s, 'ratio'), 'the setting is read');
if isfield(s, 'ratio')
    verifyEqual(testCase, s.ratio, 0.25);
end
% the same setting in the old shape, written by hand (the builder writes it
% only while the schema declares it): refused
old = c;
old.parameters = struct('variable', p.variable, ...
    'quantity', struct('value', 0.25, 'source_value', '0.25'));
verifyError(testCase, @() did2.build.compressionCodec(old), ...
    'did2:read:oldNumericShapeReMigrate', 'the old shape is refused');
% and what the builder does with 'old' depends on the schema it runs on
did2.build.numericShape('old');
if did2.unittest.helpers.oldListShapeDeclared()
    o = did2.build.compression('gzip', 'Settings', struct('ratio', 0.25));
    op = o.parameters;
    if iscell(op); op = op{1}; end
    verifyTrue(testCase, isfield(op, 'quantity') && ~isfield(op, 'numeric'), ...
        'the old shape writes quantity');
    verifyError(testCase, @() did2.build.compressionCodec(o), ...
        'did2:read:oldNumericShapeReMigrate', 'the built old shape is refused');
else
    % did-schema without the old shape (numeric shape plan section 9 step 4)
    verifyError(testCase, @() did2.build.compression('gzip', 'Settings', ...
        struct('ratio', 0.25)), 'did2:build:unknownField');
end
end

% ===================== writing: the char schema ============================

function testACharSchemaGetsTheCodecName(testCase)
assumeFalse(testCase, did2.build.compressionBlockDeclared(), ...
    'the loaded schema declares the block; the char shape is no longer written');
verifyEqual(testCase, did2.build.compression('gzip'), 'gzip');
verifyEqual(testCase, did2.build.compression('blosc-zstd'), 'blosc-zstd', 'verbatim');
verifyEmpty(testCase, did2.build.compression(''));
% the inner compressor the spelling names is not a setting beyond the name
verifyEqual(testCase, did2.build.compression('blosc-zstd', 'Settings', ...
    struct('cname', 'zstd')), 'blosc-zstd');
verifyError(testCase, @() did2.build.compression('blosc-zstd', 'Settings', ...
    struct('cname', 'zstd', 'clevel', 5)), 'did2:build:compressionSettingsNotDeclared');
verifyError(testCase, @() did2.build.compression('blosc-zstd', 'Settings', ...
    struct('cname', 'lz4')), 'did2:build:compressionConflict');
body = did2.build.opaqueBody(did.ido.unique_id(), 'EDAM:format_2333', ...
    'Compression', 'gzip', 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, body.data_body.compression, 'gzip');
end

% ===================== writing: the block schema ===========================

function testABlockSchemaGetsTermAndParameters(testCase)
did2.unittest.helpers.compressionBlockSchema(testCase);
c = did2.build.compression('blosc-zstd', 'Settings', ...
    '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}');
verifyEqual(testCase, c.term.name, 'Blosc', 'the codec alone is the term');
p = c.parameters;
if isstruct(p); p = num2cell(p); end
verifyEqual(testCase, numel(p), 4);
verifyEqual(testCase, cellfun(@(e) char(e.variable.name), p, 'UniformOutput', false), ...
    {'inner compressor', 'compression level', 'shuffle filter', 'compression block size'});
% the labels of the approved EMPTY terms ([compression term definitions
% approved], Jess Haley, 2026-11-01): EMPTY:0000430, 0000427, 0000429, 0000428
% [compression terms registered] (Jess Haley, 2026-11-01): the inner
% compressor is a term, Zstandard (wikidata:Q26737171) once registered
verifyTrue(testCase, isfield(p{1}, 'term'), 'the inner compressor is a term');
verifyTrue(testCase, any(strcmp(char(p{1}.term.name), {'Zstandard'})) ...
    || strcmp(char(p{1}.term.node), 'wikidata:Q26737171'), char(p{1}.term.name));
verifyEqual(testCase, double(p{2}.count), 5);
% [shuffle setting written as text] (Decided by Jess Haley, 2026-12-11): the
% shuffle filter is the text, not numcodecs' integer
verifyEqual(testCase, char(p{3}.text), 'byte', 'numcodecs 1 is "byte"');
verifyFalse(testCase, isfield(p{3}, 'count') && ~isempty(p{3}.count));
% and it reads back as written
[codec, s] = did2.build.compressionCodec(c);
verifyEqual(testCase, codec, 'blosc-zstd');
verifyEqual(testCase, jsonencode(s), '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}');
% a codec name alone: the term, no parameters (but a Blosc spelling's own
% inner compressor)
g = did2.build.compression('gzip');
% the table's name, or the registered EDAM:format_3989 "GZIP format" (whose
% synonym is gzip) once did-schema registers it ([compression terms registered])
verifyTrue(testCase, strcmp(char(g.term.name), 'gzip') ...
    || strcmp(char(g.term.node), 'EDAM:format_3989'), char(g.term.name));
verifyFalse(testCase, isfield(g, 'parameters') && ~isempty(g.parameters));
b = did2.build.compression('blosc-zstd');
verifyEqual(testCase, did2.build.compressionCodec(b), 'blosc-zstd');
% an old char value read from a document is re-written as the block
lzw = did2.build.compression(did2.build.compression('lzw'));
verifyTrue(testCase, strcmp(char(lzw.term.name), 'LZW') ...
    || strcmp(char(lzw.term.node), 'wikidata:Q2681'), char(lzw.term.name));
verifyEqual(testCase, did2.build.compressionCodec(lzw), 'lzw');
end

function testBodyBuildersWriteTheBlock(testCase)
did2.unittest.helpers.compressionBlockSchema(testCase);
sid = testCase.TestData.sid;
body = did2.build.opaqueBody(did.ido.unique_id(), 'EDAM:format_2333', ...
    'Compression', 'gzip', 'SessionId', sid);   % validated by the builder
verifyTrue(testCase, isstruct(did2.document.blockOf(body, 'data_body').compression));
verifyEqual(testCase, did2.build.compressionCodec(did2.document.blockOf(body, 'data_body').compression), 'gzip');
% a char where the schema declares the block is refused by the validator
bad = body;
bad.data_body.compression = 'gzip';
verifyError(testCase, @() did2.schema.cache.shared().validateDocument(bad), ?MException);
% a body with no compression has none
plain = did2.build.opaqueBody(did.ido.unique_id(), 'EDAM:format_2333', 'SessionId', sid);
verifyFalse(testCase, isfield(did2.document.blockOf(plain, 'data_body'), 'compression') && ~isempty(did2.document.blockOf(plain, 'data_body').compression));
end


function testTheShuffleSettingIsWrittenAsTextAndReadBackAsTheInteger(testCase)
% [shuffle setting written as text] (Decided by Jess Haley, 2026-12-11,
% did-schema did_v2_go_forward_class_audit.md): "none", "byte", "bit" or
% "auto" for numcodecs 0, 1, 2, -1; the reader maps it back to the integer
did2.unittest.helpers.compressionBlockSchema(testCase);
pairs = {0, 'none'; 1, 'byte'; 2, 'bit'; -1, 'auto'};
for k = 1:size(pairs, 1)
    c = did2.build.compression('blosc-zstd', 'Settings', ...
        struct('cname', 'zstd', 'shuffle', pairs{k, 1}));
    p = c.parameters;
    if isstruct(p); p = num2cell(p); end
    verifyEqual(testCase, char(p{2}.text), pairs{k, 2});
    [~, s] = did2.build.compressionCodec(c);
    verifyEqual(testCase, s.shuffle, pairs{k, 1}, pairs{k, 2});
    % the text given as the setting is written the same
    c2 = did2.build.compression('blosc-zstd', 'Settings', ...
        struct('cname', 'zstd', 'shuffle', pairs{k, 2}));
    verifyEqual(testCase, c2, c);
end
verifyError(testCase, @() did2.build.compression('blosc-zstd', 'Settings', ...
    struct('cname', 'zstd', 'shuffle', 3)), 'did2:build:typeMismatch');
% the reader still reads an integer written before
blk = struct('term', struct('node', '', 'name', 'Blosc'), 'parameters', {{ ...
    struct('variable', struct('node', '', 'name', 'inner compressor'), 'text', 'zstd'), ...
    struct('variable', struct('node', '', 'name', 'shuffle filter'), 'count', 2)}});
[~, s] = did2.build.compressionCodec(blk);
verifyEqual(testCase, s.shuffle, 2);
end
