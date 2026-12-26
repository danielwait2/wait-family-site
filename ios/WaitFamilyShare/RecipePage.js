// Safari runs this in the open page, so the recipe is read without loading the page again.
var RecipePage = function () {};

RecipePage.prototype = {
  run: function (parameters) {
    var tags = document.querySelectorAll('script[type="application/ld+json"]');
    parameters.completionFunction({
      url: document.URL,
      blocks: Array.from(tags).map(function (tag) { return tag.textContent; }),
    });
  },
};

// Safari looks for this name.
var ExtensionPreprocessingJS = new RecipePage();
