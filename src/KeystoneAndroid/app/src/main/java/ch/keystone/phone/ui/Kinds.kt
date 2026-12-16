package ch.keystone.phone.ui

import androidx.annotation.StringRes
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import ch.keystone.phone.R

// The names and symbols of the kinds, as in KindTitles.swift on the Mac. A kind this version doesn't know shows as Other.

@StringRes
fun insuranceTitle(kind: String): Int = when (kind) {
    "healthBasic" -> R.string.insurance_health_basic
    "healthSupplementary" -> R.string.insurance_health_supplementary
    "accident" -> R.string.insurance_accident
    "householdLiability" -> R.string.insurance_household_liability
    "householdContents" -> R.string.insurance_household_contents
    "privateLiability" -> R.string.insurance_private_liability
    "building" -> R.string.insurance_building
    "car" -> R.string.insurance_car
    "legalProtection" -> R.string.insurance_legal_protection
    "life" -> R.string.insurance_life
    "incomeProtection" -> R.string.insurance_income_protection
    "travel" -> R.string.insurance_travel
    "pet" -> R.string.insurance_pet
    else -> R.string.insurance_other
}

@StringRes
fun documentTitle(kind: String): Int = when (kind) {
    "bill" -> R.string.document_bill
    "invoice" -> R.string.document_invoice
    "letter" -> R.string.document_letter
    "notice" -> R.string.document_notice
    "contract" -> R.string.document_contract
    "policy" -> R.string.document_policy
    "statement" -> R.string.document_statement
    "payslip" -> R.string.document_payslip
    else -> R.string.document_other
}

@StringRes
fun contractTitle(kind: String): Int = when (kind) {
    "mobile" -> R.string.contract_mobile
    "internet" -> R.string.contract_internet
    "tv" -> R.string.contract_tv
    "electricity" -> R.string.contract_electricity
    "rent" -> R.string.contract_rent
    "leasing" -> R.string.contract_leasing
    "gym" -> R.string.contract_gym
    "streaming" -> R.string.contract_streaming
    "membership" -> R.string.contract_membership
    else -> R.string.contract_other
}

@StringRes
fun dateTitle(kind: String): Int = when (kind) {
    "passport" -> R.string.date_passport
    "idCard" -> R.string.date_id_card
    "drivingLicence" -> R.string.date_driving_licence
    "mfk" -> R.string.date_mfk
    "tyres" -> R.string.date_tyres
    "vignette" -> R.string.date_vignette
    else -> R.string.date_other
}

/** Built-in categories are stored in English and shown in the phone's language; the household's own as typed. */
@Composable
fun categoryTitle(category: String): String = when (category) {
    "Rent" -> stringResource(R.string.category_rent)
    "Bills" -> stringResource(R.string.category_bills)
    "Health insurance" -> stringResource(R.string.category_health_insurance)
    "Other insurance" -> stringResource(R.string.category_other_insurance)
    "Groceries" -> stringResource(R.string.category_groceries)
    "Transport" -> stringResource(R.string.category_transport)
    "Subscriptions" -> stringResource(R.string.category_subscriptions)
    "Taxes" -> stringResource(R.string.category_taxes)
    "Pillar 3a" -> stringResource(R.string.category_pillar_3a)
    "Pension fund buy-in" -> stringResource(R.string.category_pension_fund_buy_in)
    "Childcare" -> stringResource(R.string.category_childcare)
    "Medical costs" -> stringResource(R.string.category_medical_costs)
    "Donations" -> stringResource(R.string.category_donations)
    "Other" -> stringResource(R.string.category_other)
    else -> category
}

fun insuranceIcon(kind: String): ImageVector = when (kind) {
    "healthBasic", "healthSupplementary" -> Icons.Outlined.MedicalServices
    "accident" -> Icons.Outlined.Healing
    "householdLiability", "householdContents" -> Icons.Outlined.Chair
    "privateLiability" -> Icons.Outlined.Shield
    "building" -> Icons.Outlined.Home
    "car" -> Icons.Outlined.DirectionsCar
    "legalProtection" -> Icons.Outlined.Balance
    "life" -> Icons.Outlined.FavoriteBorder
    "incomeProtection" -> Icons.Outlined.Payments
    "travel" -> Icons.Outlined.Flight
    "pet" -> Icons.Outlined.Pets
    else -> Icons.Outlined.Umbrella
}

fun documentIcon(kind: String): ImageVector = when (kind) {
    "bill", "invoice" -> Icons.Outlined.Description
    "letter", "notice" -> Icons.Outlined.MailOutline
    "contract" -> Icons.Outlined.Draw
    "policy" -> Icons.Outlined.Umbrella
    "statement" -> Icons.Outlined.ListAlt
    "payslip" -> Icons.Outlined.Payments
    else -> Icons.Outlined.InsertDriveFile
}

fun contractIcon(kind: String): ImageVector = when (kind) {
    "mobile" -> Icons.Outlined.Smartphone
    "internet" -> Icons.Outlined.Wifi
    "tv" -> Icons.Outlined.Tv
    "electricity" -> Icons.Outlined.Bolt
    "rent" -> Icons.Outlined.Home
    "leasing" -> Icons.Outlined.DirectionsCar
    "gym" -> Icons.Outlined.FitnessCenter
    "streaming" -> Icons.Outlined.PlayCircle
    "membership" -> Icons.Outlined.CardMembership
    else -> Icons.Outlined.Description
}

fun dateIcon(kind: String): ImageVector = when (kind) {
    "passport" -> Icons.Outlined.Public
    "idCard" -> Icons.Outlined.Badge
    "drivingLicence" -> Icons.Outlined.DirectionsCar
    "mfk" -> Icons.Outlined.Build
    "tyres" -> Icons.Outlined.AcUnit
    "vignette" -> Icons.Outlined.AddRoad
    else -> Icons.Outlined.CalendarMonth
}
