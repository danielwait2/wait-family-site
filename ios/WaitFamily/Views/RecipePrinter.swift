import UIKit

@MainActor
enum RecipePrinter {
    /// Opens the system print screen, which can also save the recipe as a PDF.
    static func present(_ printout: RecipePrintout) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.jobName = printout.recipe.title
        info.outputType = .general
        controller.printInfo = info
        controller.printFormatter = formatter(for: printout)
        controller.present(animated: true)
    }

    static func formatter(for printout: RecipePrintout) -> UIPrintFormatter {
        let formatter = UIMarkupTextPrintFormatter(markupText: printout.html)
        formatter.perPageContentInsets = UIEdgeInsets(top: 43, left: 43, bottom: 43, right: 43) // 0.6 inches, like the site.
        return formatter
    }
}
