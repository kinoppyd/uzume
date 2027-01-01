// Reuse the libprism built with Spinel. Only identifiers from this switch
// and numeric offsets cross the FFI boundary. Never evaluate the input.
#include <prism.h>

struct ranges {
    const uint8_t *start;
    pm_buffer_t *out;
};

static bool visit(const pm_node_t *node, void *data) {
    struct ranges *ranges = data;
    const char *kind;
    switch (node->type) {
#define KIND(tag, name) case PM_##tag##_NODE: kind = #name "Node"; break
        KIND(CALL, Call);
        KIND(DEF, Def);
        KIND(IF, If);
        KIND(UNLESS, Unless);
        KIND(CASE, Case);
        KIND(WHILE, While);
        KIND(UNTIL, Until);
        KIND(ARRAY, Array);
        KIND(HASH, Hash);
        KIND(BLOCK, Block);
        KIND(LAMBDA, Lambda);
        KIND(RETURN, Return);
        KIND(YIELD, Yield);
        KIND(STRING, String);
        KIND(INTERPOLATED_STRING, InterpolatedString);
        KIND(CLASS_VARIABLE_WRITE, ClassVariableWrite);
        KIND(GLOBAL_VARIABLE_WRITE, GlobalVariableWrite);
        KIND(INSTANCE_VARIABLE_WRITE, InstanceVariableWrite);
        KIND(LOCAL_VARIABLE_WRITE, LocalVariableWrite);
        KIND(CONSTANT_WRITE, ConstantWrite);
#undef KIND
        default: return true;
    }
    pm_buffer_append_format(ranges->out, "%s[\"%s\",%td,%td]",
        ranges->out->length > 1 ? "," : "", kind,
        node->location.start - ranges->start, node->location.end - ranges->start);
    return true;
}

// Spinel copies :str results. Keep the buffer until the next call.
const char *uzume_nodes(const char *source, size_t length) {
    static _Thread_local pm_buffer_t out;
    if (out.value) pm_buffer_free(&out);
    out = (pm_buffer_t){0};
    if (!pm_buffer_init(&out)) return "null";
    pm_parser_t parser;
    struct ranges ranges = {(const uint8_t *)source, &out};
    pm_parser_init(&parser, ranges.start, length, NULL);
    pm_node_t *root = pm_parse(&parser);
    bool valid = root && !parser.error_list.size;
    if (valid) {
        pm_buffer_append_byte(&out, '[');
        pm_visit_node(root, visit, &ranges);
        pm_buffer_append_byte(&out, ']');
        pm_buffer_append_byte(&out, 0);
    }
    if (root) pm_node_destroy(&parser, root);
    pm_parser_free(&parser);
    return valid ? out.value : "null";
}
