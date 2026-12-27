export function javascriptRanges(parser,source) {
  const tree=parser.parse(source);
  if (!tree) return null;
  try {
    if (tree.rootNode.hasError) return null;
    const nodes=[];
    function visit(node) {
      if (/(?:_expression|_declaration|_statement)$/.test(node.type) ||
          ['array','object','string','template_string','arrow_function'].includes(node.type)) {
        nodes.push({kind:node.type,start:node.startIndex,end:node.endIndex});
      }
      for (const child of node.namedChildren) visit(child);
    }
    visit(tree.rootNode);
    return nodes;
  } finally { tree.delete(); }
}
