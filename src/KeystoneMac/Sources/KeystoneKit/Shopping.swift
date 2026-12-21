import Foundation

/// The parts of the shopping list (S-087), from what is bought every week to what is bought once in years.
public enum ShoppingGroup: String, Codable, CaseIterable, Sendable {
    case groceries, supplies, children, home, clothes, other

    /// The group an item most likely belongs to, from its words in German or English; `other` when nothing tells.
    public static func guess(_ name: String) -> ShoppingGroup {
        let typed = Shopping.key(name).split { !$0.isLetter }.map(String.init)
        // "Kinderbett" is for children before it is furniture, so the special groups are asked first.
        for group in [children, supplies, clothes, home, groceries] where typed.contains(where: { word in words[group]!.contains { fits(word, $0) } }) { return group }
        return other
    }

    /// German joins words: "Vollmilch" and "Milchreis" are both milk. Short words only count whole or at the end, so "Reisetasche" isn't rice.
    private static func fits(_ word: String, _ known: String) -> Bool {
        word == known || (known.count >= 4 && word.hasSuffix(known)) || (known.count >= 5 && word.hasPrefix(known))
    }

    private static let words: [ShoppingGroup: [String]] = [
        .children: ["baby", "babies", "kinder", "windel", "windeln", "nappy", "nappies", "diaper", "diapers", "stroller", "pram", "buggy", "schoppen", "nuggi",
                    "wickel", "spielzeug", "toy", "toys", "pampers", "schulthek", "crib"],
        .supplies: ["waschmittel", "abwaschmittel", "spulmittel", "putzmittel", "reiniger", "detergent", "softener", "weichspuler", "dishwasher", "geschirrspul", "tabs",
                    "tablets", "papier", "tissues", "tissue", "taschentucher", "toilet", "abfallsacke", "kehrichtsacke", "trash", "garbage", "bin", "seife", "soap", "shampoo",
                    "duschgel", "shower", "zahnpasta", "toothpaste", "zahnburste", "toothbrush", "deo", "deodorant", "schwamm", "sponge", "sponges", "batterien", "batteries",
                    "gluhbirne", "bulb", "bulbs", "kerzen", "candles", "alufolie", "foil", "pflaster", "plasters", "creme", "cleaner", "cleaning", "paper", "towels"],
        .clothes: ["schuhe", "shoes", "boots", "stiefel", "jacke", "jacket", "coat", "mantel", "hose", "hosen", "trousers", "jeans", "hemd", "shirt", "shirts", "pullover",
                   "sweater", "socken", "socks", "unterwasche", "underwear", "kleid", "dress", "rock", "mutze", "hat", "handschuhe", "gloves", "schal", "scarf", "pyjama",
                   "kleider", "clothes", "gurtel", "belt"],
        .home: ["sofa", "couch", "sessel", "armchair", "stuhl", "stuhle", "chair", "chairs", "tisch", "table", "desk", "bett", "bed", "matratze", "mattress", "schrank",
                "wardrobe", "cupboard", "regal", "shelf", "shelves", "lampe", "lamp", "teppich", "rug", "carpet", "vorhang", "vorhange", "curtain", "curtains", "kissen",
                "pillow", "pillows", "cushion", "bettwasche", "duvet", "staubsauger", "vacuum", "waschmaschine", "washing", "kuhlschrank", "fridge", "backofen", "oven",
                "mixer", "toaster", "kaffeemaschine", "fernseher", "television", "tv", "pfanne", "pan", "pfannen", "geschirr", "besteck", "glaser", "bohrmaschine", "drill",
                "mobel", "furniture", "spiegel", "mirror", "grill"],
        .groceries: ["milch", "milk", "brot", "bread", "brotli", "gipfeli", "butter", "kase", "cheese", "joghurt", "yogurt", "yoghurt", "quark", "rahm", "cream", "eier", "eggs",
                     "ei", "egg", "mehl", "flour", "zucker", "sugar", "salz", "salt", "pfeffer", "pepper", "reis", "rice", "pasta", "teigwaren", "nudeln", "noodles", "spaghetti",
                     "kartoffel", "kartoffeln", "potato", "potatoes", "zwiebel", "zwiebeln", "onion", "onions", "knoblauch", "garlic", "tomate", "tomaten", "tomato", "tomatoes",
                     "gurke", "gurken", "cucumber", "salat", "salad", "lettuce", "ruebli", "rubli", "karotten", "carrot", "carrots", "broccoli", "paprika", "peperoni", "zucchetti",
                     "gemuse", "vegetables", "fruchte", "obst", "fruit", "apfel", "apple", "apples", "birne", "birnen", "pear", "pears", "banane", "bananen", "banana", "bananas",
                     "orange", "orangen", "oranges", "zitrone", "zitronen", "lemon", "lemons", "beeren", "berries", "trauben", "grapes", "poulet", "chicken", "fleisch", "meat",
                     "hackfleisch", "wurst", "sausage", "sausages", "schinken", "ham", "fisch", "fish", "lachs", "salmon", "linsen", "lentils", "bohnen", "beans", "tofu",
                     "muesli", "musli", "cereal", "haferflocken", "oats", "honig", "honey", "konfiture", "jam", "schokolade", "chocolate", "guetzli", "cookies", "biscuits",
                     "chips", "nusse", "nuts", "kaffee", "coffee", "tee", "tea", "wasser", "water", "saft", "juice", "bier", "beer", "wein", "wine", "ol", "oil", "olivenol",
                     "essig", "vinegar", "sauce", "senf", "mustard", "ketchup", "pizza", "suppe", "soup", "glace", "gewurz", "gewurze", "spices", "curry"],
    ]
}

public enum Shopping {
    /// How long something bought stays on the phones, to put it back.
    public static let boughtDays = 14

    /// Two items are the same when only capitals, accents or spaces differ.
    public static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_CH"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
