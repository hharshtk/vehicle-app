import Foundation
import SwiftUI
import VehicleCore

extension VehicleSnapshot {
  /// The loan to show with the vehicle: the one being paid, or one that is paid off but not yet wrapped up.
  var currentLoan: LoanReport? {
    loans.first { !$0.isFinished } ?? loans.last { $0.loan.closingSteps.count < LoanClosingStep.allCases.count }
  }
}

extension GarageModel {
  func loan(_ id: UUID) -> LoanReport? { (garage.vehicles + garage.archived).lazy.flatMap(\.loans).first { $0.id == id } }

  /// Marks one instalment as paid. It makes no expense, so the costs of the vehicle stay as they are.
  func pay(_ report: LoanReport, _ line: LoanReport.Line, closing sheet: DismissAction? = nil) async {
    let entry = report.loan.pay(line, on: context.today)
    await save([entry], notice: format.loanWords.paid, haptic: .success, undo: { await self.takeBack([entry]) }, closing: sheet)
  }

  func toggle(_ step: LoanClosingStep, of loan: Loan) async {
    var changed = loan
    if changed.closingSteps.remove(step) == nil { changed.closingSteps.insert(step) }
    await save([changed], haptic: .selection)
  }
}
