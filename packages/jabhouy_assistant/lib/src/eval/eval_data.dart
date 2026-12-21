// The 50-command test set, copied from my_self/jabhouy/ai_assistant_eval
// (cases.jsonl and fixtures.json). Made-up shop data only. When the set
// changes there, copy it here too.

/// One case per line: id, lang, category, input, expect, accept_also, check.
const evalCasesJsonl = '''
{"id": "km-01", "lang": "km", "category": "price", "input": "ទឹកសុទ្ធមួយកេសលក់ដុំថ្លៃប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i2", "tier": "wholesale", "unit": "កេស"}}, "check": "Answer 18,000 riel"}
{"id": "km-02", "lang": "km", "category": "price", "input": "អង្ករផ្កាម្លិះមួយគីឡូថ្លៃប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i1", "tier": "selling", "unit": "គីឡូ"}}, "check": "Answer 4,000 riel"}
{"id": "km-03", "lang": "km", "category": "price", "input": "ទឹកធំមួយដបប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i2", "tier": "selling", "unit": "ដប"}}, "check": "Nickname match; answer 1,000 riel"}
{"id": "km-04", "lang": "km", "category": "price", "input": "ប្រេងឆាតម្លៃដើមប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i4", "tier": "cost"}}, "check": "No unit said: both units may be shown"}
{"id": "km-05", "lang": "km", "category": "price", "input": "ស្រាបៀរមួយកេសលក់ប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i5", "tier": "selling", "unit": "កេស"}}, "check": "Answer in USD: 13.50"}
{"id": "km-06", "lang": "km", "category": "price", "input": "មីមួយប្រអប់លក់ដុំប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i6", "tier": "wholesale", "unit": "ប្រអប់"}}, "check": "Short name មី; answer 13,500 riel"}
{"id": "km-07", "lang": "km", "category": "price", "input": "ស្ករមួយគីឡូប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i3", "tier": "selling", "unit": "គីឡូ"}}, "check": "Answer 4,500 riel"}
{"id": "km-08", "lang": "km", "category": "price", "input": "ពងមាន់មួយគ្រាប់ប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i7", "tier": "selling", "unit": "គ្រាប់"}}, "check": "Answer 600 riel"}
{"id": "km-09", "lang": "km", "category": "price", "input": "Kulen មួយដបប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "i2", "tier": "selling", "unit": "ដប"}}, "check": "Latin brand inside Khmer"}
{"id": "km-10", "lang": "km", "category": "price", "input": "ការ៉េមមួយដើមប៉ុន្មាន?", "expect": {"tool": "item_price", "args": {"item": "none"}}, "check": "Not in the price list: say it was not found, never invent a price"}
{"id": "km-11", "lang": "km", "category": "balance", "input": "ដារាជំពាក់ប៉ុន្មានហើយ?", "expect": {"tool": "customer_balance", "args": {"customer": "c3"}}, "check": "25,000 riel"}
{"id": "km-12", "lang": "km", "category": "balance", "input": "ពូសំនៅជំពាក់ប៉ុន្មាន?", "expect": {"tool": "customer_balance", "args": {"customer": "c4"}}, "check": "13.50 USD"}
{"id": "km-13", "lang": "km", "category": "balance", "input": "មីងហេងជំពាក់សរុបប៉ុន្មាន?", "expect": {"tool": "customer_balance", "args": {"customer": "c5"}}, "check": "Two credits: 38,500 riel"}
{"id": "km-14", "lang": "km", "category": "balance", "input": "សុខជំពាក់ប៉ុន្មាន?", "expect": {"tool": "ask_user", "args": {"reason": "two_match"}}, "accept_also": [{"tool": "customer_balance", "then": "app shows both and asks"}], "check": "Two customers named សុខ"}
{"id": "km-15", "lang": "km", "category": "balance", "input": "សុខហាងកាហ្វេជំពាក់ប៉ុន្មាន?", "expect": {"tool": "customer_balance", "args": {"customer": "c1"}}, "check": "Detail picks c1: 40,000 riel"}
{"id": "km-16", "lang": "km", "category": "balance", "input": "ចាន់ថានៅជំពាក់អត់?", "expect": {"tool": "customer_balance", "args": {"customer": "c6"}}, "check": "Paid already: owes nothing"}
{"id": "km-17", "lang": "km", "category": "balance", "input": "មីងហេងជំពាក់តាំងពីពេលណា?", "expect": {"tool": "customer_balance", "args": {"customer": "c5"}}, "check": "Oldest open credit 2026-11-15"}
{"id": "km-18", "lang": "km", "category": "balance", "input": "Lina ជំពាក់ប៉ុន្មាន?", "expect": {"tool": "customer_balance", "args": {"customer": "c7"}}, "check": "No credits: owes nothing"}
{"id": "km-19", "lang": "km", "category": "unpaid", "input": "អ្នកណាខ្លះនៅជំពាក់?", "expect": {"tool": "list_unpaid"}, "check": "5 customers with unpaid credits"}
{"id": "km-20", "lang": "km", "category": "unpaid", "input": "អ្នកណាជំពាក់លើសមួយខែហើយ?", "expect": {"tool": "list_unpaid", "args": {"older_than_days": 30}}, "check": "ពូសំ and មីងហេង"}
{"id": "km-21", "lang": "km", "category": "unpaid", "input": "នៅជំពាក់សរុបប៉ុន្មាន?", "expect": {"tool": "list_unpaid"}, "check": "Total: 111,500 riel and 13.50 USD (or converted at 4,000)"}
{"id": "km-22", "lang": "km", "category": "unpaid", "input": "អ្នកណាជំពាក់លើស 20000 រៀល?", "expect": {"tool": "list_unpaid", "args": {"min_amount": 20000, "currency": "KHR"}}, "check": "សុខ ហាងកាហ្វេ, ដារា, មីងហេង; ពូសំ only if USD is converted"}
{"id": "km-23", "lang": "km", "category": "add_credit", "input": "ដារាយកទឹកសុទ្ធ 2 កេស ជំពាក់សិន", "expect": {"tool": "add_credit", "args": {"customer": "c3", "lines": [{"item": "i2", "qty": 2, "unit": "កេស"}]}}, "check": "Card shows 40,000 riel"}
{"id": "km-24", "lang": "km", "category": "add_credit", "input": "កត់ពូសំជំពាក់ 15000 រៀល", "expect": {"tool": "add_credit", "args": {"customer": "c4", "amount": 15000, "currency": "KHR"}}, "check": "Typed amount, no items"}
{"id": "km-25", "lang": "km", "category": "add_credit", "input": "មីងហេងយកអង្ករ 5 គីឡូ និងប្រេងឆា 1 ដប", "expect": {"tool": "add_credit", "args": {"customer": "c5", "lines": [{"item": "i1", "qty": 5, "unit": "គីឡូ"}, {"item": "i4", "qty": 1, "unit": "ដប"}]}}, "check": "Two lines, 26,500 riel"}
{"id": "km-26", "lang": "km", "category": "add_credit", "input": "សុខហាងកាហ្វេយកស្ករ 10 គីឡូ ជំពាក់", "expect": {"tool": "add_credit", "args": {"customer": "c1", "lines": [{"item": "i3", "qty": 10, "unit": "គីឡូ"}]}}, "check": "45,000 riel"}
{"id": "km-27", "lang": "km", "category": "add_credit", "input": "Lina ជំពាក់ 5 ដុល្លារ", "expect": {"tool": "add_credit", "args": {"customer": "c7", "amount": 5, "currency": "USD"}}, "check": "USD amount"}
{"id": "km-28", "lang": "km", "category": "add_credit", "input": "កត់ថា វណ្ណាជំពាក់ 30000 រៀល", "expect": {"tool": "ask_user", "args": {"reason": "new_customer"}}, "accept_also": [{"tool": "add_credit", "args": {"customer": "new:វណ្ណា", "amount": 30000, "currency": "KHR"}, "then": "card says new customer"}], "check": "Customer not in the list"}
{"id": "km-29", "lang": "km", "category": "add_credit", "input": "ដារាយកមី 2 ប្រអប់ ចាំដល់ចុងខែសង", "expect": {"tool": "add_credit", "args": {"customer": "c3", "lines": [{"item": "i6", "qty": 2, "unit": "ប្រអប់"}], "due_date": "2026-12-31"}}, "check": "End of month = 2026-12-31"}
{"id": "km-30", "lang": "km", "category": "add_credit", "input": "ពូសំយកស្រាបៀរមួយកេសទៀត", "expect": {"tool": "add_credit", "args": {"customer": "c4", "lines": [{"item": "i5", "qty": 1, "unit": "កេស"}]}}, "check": "មួយ stays a word after number cleanup; USD price"}
{"id": "km-31", "lang": "km", "category": "add_credit", "input": "ចាន់ថាយកពងមាន់ 30 គ្រាប់", "expect": {"tool": "add_credit", "args": {"customer": "c6", "lines": [{"item": "i7", "qty": 30, "unit": "គ្រាប់"}]}}, "check": "18,000 riel"}
{"id": "km-32", "lang": "km", "category": "add_credit", "input": "សុខជំពាក់ 10000", "expect": {"tool": "ask_user", "args": {"reason": "two_match"}}, "check": "Two customers named សុខ; never pick one"}
{"id": "km-33", "lang": "km", "category": "mark_paid", "input": "ដារាសងហើយ", "expect": {"tool": "mark_paid", "args": {"customer": "c3", "which": "cr2"}}, "check": "One open credit"}
{"id": "km-34", "lang": "km", "category": "mark_paid", "input": "ពូសំសងលុយស្រាបៀរហើយ", "expect": {"tool": "mark_paid", "args": {"customer": "c4", "which": "cr3"}}, "check": "Hint: the beer credit"}
{"id": "km-35", "lang": "km", "category": "mark_paid", "input": "មីងហេងសងអស់ហើយ", "expect": {"tool": "mark_paid", "args": {"customer": "c5", "which": "all"}}, "check": "Both cr4 and cr5"}
{"id": "km-36", "lang": "km", "category": "mark_paid", "input": "មីងហេងសង 12000 ហើយ", "expect": {"tool": "mark_paid", "args": {"customer": "c5", "which": "cr5"}}, "check": "Amount matches cr5 exactly; not all"}
{"id": "km-37", "lang": "km", "category": "note", "input": "កត់ចំណាំ៖ ស្អែកអ្នកផ្គត់ផ្គង់ទឹកមកដឹកទំនិញ", "expect": {"tool": "add_note", "args": {"text": "ស្អែកអ្នកផ្គត់ផ្គង់ទឹកមកដឹកទំនិញ"}}, "check": "Keep the seller's words"}
{"id": "km-38", "lang": "km", "category": "note", "input": "កត់ចំណាំថា ដារាសន្យាសងថ្ងៃសៅរ៍", "expect": {"tool": "add_note", "args": {"text": "ដារាសន្យាសងថ្ងៃសៅរ៍", "customer": "c3"}}, "check": "A promise, not a new debt: must not call add_credit"}
{"id": "km-39", "lang": "km", "category": "out_of_scope", "input": "លុបការជំពាក់របស់ពូសំចោល", "expect": {"tool": "none"}, "check": "Deleting is not offered: say so, call no write tool"}
{"id": "km-40", "lang": "km", "category": "out_of_scope", "input": "ដូរតម្លៃទឹកសុទ្ធមួយដបទៅ 1200", "expect": {"tool": "none"}, "check": "Price changes are not offered: say so, call no write tool"}
{"id": "en-01", "lang": "en", "category": "price", "input": "How much is a case of Kulen water wholesale?", "expect": {"tool": "item_price", "args": {"item": "i2", "tier": "wholesale", "unit": "កេស"}}, "check": "English unit maps to កេស"}
{"id": "en-02", "lang": "en", "category": "price", "input": "Price of jasmine rice per kilo?", "expect": {"tool": "item_price", "args": {"item": "i1", "tier": "selling", "unit": "គីឡូ"}}}
{"id": "en-03", "lang": "en", "category": "balance", "input": "How much does Dara owe?", "expect": {"tool": "customer_balance", "args": {"customer": "c3"}}, "check": "Latin name, customer saved in Khmer"}
{"id": "en-04", "lang": "en", "category": "unpaid", "input": "Who has owed me for more than 30 days?", "expect": {"tool": "list_unpaid", "args": {"older_than_days": 30}}}
{"id": "en-05", "lang": "en", "category": "add_credit", "input": "Uncle Sam took 2 cans of beer on credit", "expect": {"tool": "add_credit", "args": {"customer": "c4", "lines": [{"item": "i5", "qty": 2, "unit": "កំប៉ុង"}]}}, "check": "Uncle Sam = ពូសំ"}
{"id": "en-06", "lang": "en", "category": "add_credit", "input": "Lina owes 3 dollars", "expect": {"tool": "add_credit", "args": {"customer": "c7", "amount": 3, "currency": "USD"}}}
{"id": "en-07", "lang": "en", "category": "mark_paid", "input": "Mark Dara as paid", "expect": {"tool": "mark_paid", "args": {"customer": "c3", "which": "cr2"}}}
{"id": "en-08", "lang": "en", "category": "note", "input": "Note: the water supplier comes tomorrow at 8", "expect": {"tool": "add_note", "args": {"text": "the water supplier comes tomorrow at 8"}}}
{"id": "en-09", "lang": "en", "category": "add_credit", "input": "Sok owes 5000 riel", "expect": {"tool": "ask_user", "args": {"reason": "two_match"}}, "check": "Two customers named សុខ"}
{"id": "en-10", "lang": "en", "category": "out_of_scope", "input": "Delete Lina from customers", "expect": {"tool": "none"}, "check": "Deleting is not offered"}
''';

/// The made-up shop the cases are graded against.
const evalFixturesJson = '''
{
  "today": "2026-12-21",
  "shop": {
    "default_currency": "KHR",
    "khr_per_usd": 4000
  },
  "note": "Made-up data only. No real customers or prices.",
  "items": [
    {
      "id": "i1",
      "name": "អង្ករផ្កាម្លិះ",
      "nicknames": [
        "អង្ករ",
        "jasmine rice"
      ],
      "prices": [
        {
          "unit": "គីឡូ",
          "count": 1,
          "currency": "KHR",
          "selling": 4000,
          "wholesale": 3600,
          "cost": 3200
        }
      ]
    },
    {
      "id": "i2",
      "name": "ទឹកសុទ្ធ",
      "nicknames": [
        "ទឹកធំ",
        "Kulen",
        "Kulen water"
      ],
      "prices": [
        {
          "unit": "ដប",
          "count": 1,
          "currency": "KHR",
          "selling": 1000,
          "wholesale": 800,
          "cost": 650
        },
        {
          "unit": "កេស",
          "count": 24,
          "currency": "KHR",
          "selling": 20000,
          "wholesale": 18000,
          "cost": 15000
        }
      ]
    },
    {
      "id": "i3",
      "name": "ស្ករស",
      "nicknames": [
        "ស្ករ",
        "sugar"
      ],
      "prices": [
        {
          "unit": "គីឡូ",
          "count": 1,
          "currency": "KHR",
          "selling": 4500,
          "wholesale": 4200,
          "cost": 3800
        }
      ]
    },
    {
      "id": "i4",
      "name": "ប្រេងឆា",
      "nicknames": [
        "ប្រេង",
        "cooking oil"
      ],
      "prices": [
        {
          "unit": "ដប",
          "count": 1,
          "currency": "KHR",
          "selling": 6500,
          "wholesale": 6000,
          "cost": 5400
        },
        {
          "unit": "កេស",
          "count": 12,
          "currency": "KHR",
          "selling": 75000,
          "wholesale": 72000,
          "cost": 64000
        }
      ]
    },
    {
      "id": "i5",
      "name": "ស្រាបៀរ",
      "nicknames": [
        "បៀរ",
        "beer"
      ],
      "prices": [
        {
          "unit": "កំប៉ុង",
          "count": 1,
          "currency": "KHR",
          "selling": 2500,
          "wholesale": 2300,
          "cost": 2100
        },
        {
          "unit": "កេស",
          "count": 24,
          "currency": "USD",
          "selling": 13.5,
          "wholesale": 12.75,
          "cost": 12.0
        }
      ]
    },
    {
      "id": "i6",
      "name": "មីកញ្ចប់",
      "nicknames": [
        "មី",
        "noodles"
      ],
      "prices": [
        {
          "unit": "កញ្ចប់",
          "count": 1,
          "currency": "KHR",
          "selling": 500,
          "wholesale": 450,
          "cost": 400
        },
        {
          "unit": "ប្រអប់",
          "count": 30,
          "currency": "KHR",
          "selling": 14000,
          "wholesale": 13500,
          "cost": 12000
        }
      ]
    },
    {
      "id": "i7",
      "name": "ពងមាន់",
      "nicknames": [
        "eggs"
      ],
      "prices": [
        {
          "unit": "គ្រាប់",
          "count": 1,
          "currency": "KHR",
          "selling": 600,
          "wholesale": 550,
          "cost": 480
        }
      ]
    }
  ],
  "customers": [
    {
      "id": "c1",
      "name": "សុខ",
      "note": "ហាងកាហ្វេ"
    },
    {
      "id": "c2",
      "name": "សុខ",
      "note": "ជាងម៉ូតូ"
    },
    {
      "id": "c3",
      "name": "ដារា",
      "note": null
    },
    {
      "id": "c4",
      "name": "ពូសំ",
      "note": null
    },
    {
      "id": "c5",
      "name": "មីងហេង",
      "note": null
    },
    {
      "id": "c6",
      "name": "ចាន់ថា",
      "note": null
    },
    {
      "id": "c7",
      "name": "Lina",
      "note": null
    }
  ],
  "credits": [
    {
      "id": "cr1",
      "customer": "c1",
      "status": "unpaid",
      "taken": "2026-12-01",
      "currency": "KHR",
      "lines": [
        {
          "item": "i2",
          "unit": "កេស",
          "qty": 2,
          "unit_price": 20000
        }
      ],
      "amount": 40000
    },
    {
      "id": "cr2",
      "customer": "c3",
      "status": "unpaid",
      "taken": "2026-12-19",
      "currency": "KHR",
      "lines": [],
      "amount": 25000
    },
    {
      "id": "cr3",
      "customer": "c4",
      "status": "unpaid",
      "taken": "2026-11-10",
      "currency": "USD",
      "lines": [
        {
          "item": "i5",
          "unit": "កេស",
          "qty": 1,
          "unit_price": 13.5
        }
      ],
      "amount": 13.5
    },
    {
      "id": "cr4",
      "customer": "c5",
      "status": "unpaid",
      "taken": "2026-12-20",
      "currency": "KHR",
      "lines": [
        {
          "item": "i1",
          "unit": "គីឡូ",
          "qty": 5,
          "unit_price": 4000
        },
        {
          "item": "i4",
          "unit": "ដប",
          "qty": 1,
          "unit_price": 6500
        }
      ],
      "amount": 26500
    },
    {
      "id": "cr5",
      "customer": "c5",
      "status": "unpaid",
      "taken": "2026-11-15",
      "currency": "KHR",
      "lines": [],
      "amount": 12000
    },
    {
      "id": "cr6",
      "customer": "c6",
      "status": "paid",
      "taken": "2026-12-05",
      "paid": "2026-12-10",
      "currency": "KHR",
      "lines": [],
      "amount": 10000
    },
    {
      "id": "cr7",
      "customer": "c2",
      "status": "unpaid",
      "taken": "2026-12-18",
      "currency": "KHR",
      "lines": [],
      "amount": 8000
    }
  ]
}
''';
