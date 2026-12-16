package ch.keystone.phone.core

import java.math.BigDecimal
import java.math.RoundingMode
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale

/** Swiss money text, as on the Mac: "CHF 1'234", with centimes only where there are some. */
object Money {
    fun exact(value: BigDecimal): String {
        val cents = value.stripTrailingZeros().scale() > 0
        val symbols = DecimalFormatSymbols(Locale.ROOT).apply { groupingSeparator = '\''; decimalSeparator = '.' }
        val format = DecimalFormat(if (cents) "#,##0.00" else "#,##0", symbols).apply { roundingMode = RoundingMode.HALF_EVEN }
        return (if (value.signum() < 0) "−CHF " else "CHF ") + format.format(value.abs())
    }

    /** Reads what people type: "1'234.50", "1234,50", "CHF 89". Null when it isn't an amount. */
    fun parse(text: String): BigDecimal? {
        var s = text.replace("CHF", "", ignoreCase = true).filterNot { it in "'’  " }
        if ("," in s && "." !in s) s = s.replace(',', '.')
        s = s.replace(",", "")
        return if (Regex("""\d+(\.\d{0,2})?""").matches(s)) BigDecimal(s.trimEnd('.')) else null
    }
}
