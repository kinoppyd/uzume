import markdown from 'shiki/langs/markdown.mjs';

// Extend Markdown only for examples of Uzume manuscripts in the static guide.
const [base] = markdown;
const delimiter = {0:{name:'keyword'}};
export default {
  ...base,
  patterns:[
    // Shiki's Markdown grammar embeds Ruby, but has no ERB fence.
    {begin:'^```erb$', end:'^```$', beginCaptures:delimiter, endCaptures:delimiter,
      patterns:[{include:'text.html.erb#tags'}, {include:'text.html.basic'}]},
    {begin:'^::: (irb|spectrogram)$', end:'^:::$', beginCaptures:delimiter, endCaptures:delimiter,
      patterns:[{include:'source.yaml'}]},
    {begin:'^([+]{3}|---(?= +[{])|:::|[{]:)', end:'$', beginCaptures:delimiter,
      patterns:[
        {match:'[a-zA-Z][\\w-]*(?==)', name:'entity.other.attribute-name'},
        {match:'"[^"]*"|#[\\w-]+', name:'string'},
        {match:'[0-9]+', name:'constant.numeric'}
      ]},
    ...base.patterns
  ]
};
