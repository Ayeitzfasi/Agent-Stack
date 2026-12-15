// The project's formatting rules. Prettier's defaults, written out so they are easy to find.
// "npm run format" fixes formatting; scripts/check.sh only checks it. Both leave Markdown
// alone (the '!**/*.md' in package.json): it is prose, written by people and agents.
export default {
  printWidth: 100,
  semi: true,
  singleQuote: false,
  trailingComma: "all",
};
