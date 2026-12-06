import SwiftData
import SwiftUI
import KeystoneKit

/// Retirement ▸ Plan for 65: what the household will need, what it will have, the gap, and when to take out 3a (S-029).
struct PlanFor65Tab: View {
    @Environment(AppModel.self) private var model
    @Query private var accounts: [PensionAccount]
    @Query private var statements: [PensionStatement]
    @Query private var members: [Member]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let plan = model.retirementPlan()
        if plan.people.isEmpty {
            ContentUnavailableView {
                Label("Nothing to Plan Yet", systemImage: "chart.line.uptrend.xyaxis")
            } description: {
                Text("Add the yearly letters of your AHV, pension fund and 3a accounts to see what you’ll have at 65.")
            } actions: {
                Button("Add Pension Account") { model.newPensionAccount() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.lg) {
                    HStack(alignment: .top, spacing: Space.md) {
                        NeedTile(need: plan.needPerMonth)
                        Tile(title: "Expected Income", value: perMonth(plan.incomePerMonth), negative: false, action: nil) {
                            Text("Pensions \(Money.text(plan.pensionPerMonth)) · savings \(Money.text(plan.capitalPerMonth)) over \(RetirementPlan.capitalYears) years")
                        }
                        Tile(title: "Gap", value: perMonth(plan.gapPerMonth), negative: plan.gapPerMonth > 0, action: nil) {
                            ProgressView(value: plan.coveredShare)
                                .accessibilityLabel("Covered")
                            Text(plan.gapPerMonth > 0
                                 ? String(localized: "\(plan.coveredShare.formatted(.percent.precision(.fractionLength(0)))) covered")
                                 : String(localized: "Pensions and savings cover it"))
                        }
                    }
                    .gridProbe("tiles", area: "plan65")
                    VStack(alignment: .leading, spacing: Space.lg) {
                        ForEach(plan.people, id: \.name) { person in
                            PersonPlanCard(person: person, member: members.first { $0.name == person.name })
                        }
                    }
                    .gridProbe("people", area: "plan65")
                    GuideNote("Savings are spread over 20 years from 65, without interest or inflation. Pensions are what your letters project. A guide, not financial advice.")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("plan65")
            }
        }
    }

    private func perMonth(_ value: Decimal) -> String { String(localized: "\(Money.text(value)) / month") }
}

/// What is needed a month, with the share of today's living costs as a stepper.
private struct NeedTile: View {
    @Environment(AppModel.self) private var model
    let need: Decimal

    var body: some View {
        let percent = Binding { model.settings.retirementNeedPercent } set: { model.settings.retirementNeedPercent = $0; model.save() }
        Tile(title: "Needed in Retirement", value: String(localized: "\(Money.text(need)) / month"), negative: false, action: nil) {
            Stepper(value: percent, in: 40...120, step: 5) {
                Text("\(percent.wrappedValue)% of today’s living costs")
            }
            .help("Many people need 70 to 80% of what they spend today")
        }
    }
}

private struct PersonPlanCard: View {
    @Environment(AppModel.self) private var model
    let person: RetirementPlan.PersonResult
    let member: Member?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .top, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(person.name).font(.headline)
                    if let year = person.retirementYear {
                        Text(year > Day.today.year
                             ? String(localized: "Turns 65 in \(String(year)), in \(year - Day.today.year) years")
                             : String(localized: "Turned 65 in \(String(year))"))
                            .foregroundStyle(.secondary)
                    } else if let member {
                        Button("Add Birth Date") { model.edit(member) }
                            .help("The plan needs the year \(member.name) was born")
                    }
                }
                Spacer()
                figure("Pensions", String(localized: "\(Money.text(person.pensionPerMonth)) / month"))
                figure("Savings at 65", Money.text(person.capitalAtRetirement))
            }
            if !person.withdrawals.isEmpty {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Taking Out Pillar 3a").font(.subheadline.weight(.semibold))
                    ForEach(person.withdrawals, id: \.account) { withdrawal in
                        Text("\(withdrawal.account): at \(withdrawal.age), in \(String(withdrawal.year)) · about \(Money.text(withdrawal.amount))")
                            .monospacedDigit()
                    }
                    if person.withdrawals.count == 1 {
                        Text("With one 3a account, all of it is taken out in one year. Opening a second and third account lets you spread it and pay less tax.")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .card()
    }

    private func figure(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: Space.xs) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.semibold)).monospacedDigit()
        }
    }
}
