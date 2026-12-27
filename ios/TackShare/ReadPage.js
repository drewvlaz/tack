const MAX_HTML_LENGTH = 4 * 1024 * 1024;

function readHTML() {
  const html = document.documentElement.outerHTML;
  if (html.length <= MAX_HTML_LENGTH) {
    return html;
  }
  const page = document.documentElement.cloneNode(true);
  page.querySelectorAll('style, svg, iframe').forEach((node) => node.remove());
  return page.outerHTML;
}

var ExtensionPreprocessingJS = {
  run({ completionFunction }) {
    completionFunction({
      url: location.href,
      title: document.title,
      html: readHTML(),
    });
  },
};
