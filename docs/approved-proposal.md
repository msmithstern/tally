# DSL Proposal: Tally (Approved Version)

> Graded 10/10 ("Good response!"). Grader comment: "Fun example!"
> This is the version the final project must be measured against. Differences go in DEVIATIONS.md.

## Domain

Budgeting. More specifically, handling your personal data and enacting your own budgeting rules to fit your budgeting needs.

## Data

The language will mostly consume transactions across different financial accounts. For example, it can take in CSV data from your credit card (with information like merchant, date, amount, memo, etc.). It will also be able to handle different accounts and their types, like credit, checking, and savings. There will also be information on paychecks and reimbursements. Reimbursements are things like I paid $100 for a group dinner, but my friends Venmoed me, so I only paid $20. (This also may be represented by something like "effective cost"). On this note, there will be a notion of people you are splitting costs with and how much they owe you (for example, a partner or roommates or something).

## Operations

You will be able to categorize purchases based on user-defined rules (Trader Joe's goes in the grocery category). You can also deduplicate data based on a rule defined by the user. I can upload data and overlap the time ranges to ensure there is no data loss. For example, I can overlap time ranges and write a rule to get rid of any transactions that match in date, amount, merchant, and memo. You can link a reimbursement (as described above). You can specify aggregates over periods of time like a paycheck window, month, or year. You can also specify spending limits or negative limits.

## Semantic Properties

There will be three types of rules that will be essential: categorization, deduplication, and linking. There will also be periods that are defined by specific dates within a calendar (month/paycheck). All computations are abstracted from original data. While CSVs will be able to be loaded in, the language will also support inline creation of data.

A rule conflict can't apply. For example, a transaction can't appear in two different categories. Split shares can't exceed the original charge.

Rule conflicts will be baked into the language. The rules themselves will be defined by the user. A rule that a user writes cannot overlap with another. So the language automatically checks the rules and throws them back to the user if they overlap. The user has to write rules that don't overlap.

## Errors

I anticipate there will be both static and dynamic errors. There will be static errors about overlapping rules. There will be dynamic errors about over-reimbursement or if balances on savings accounts are negative. There may also be warnings for unmatched or uncategorized transactions.

## Exclusions

There will be no support for multiple currencies. Everything will be assumed to be in the same currency. There are people who bank in multiple currencies, but this is rarer, and I'm deciding it's out of scope here, especially because I want this to be all done locally. Traveling is still accounted for in the sense that when you make a purchase in a local currency, your credit card charges you in your banking currency.

## Human Factors

Geared towards those with a programming background, so it isn't necessarily beginner-friendly. In this same vein, since it's made for budgeting, it should be unforgiving in terms of errors when things don't line up.

## Notations

Perhaps borrowing the accounting notation of parentheses for negative numbers.

## Tooling

CSV integration. CSV loading input and support for exporting data the program produces as a CSV (see anything else below).

## Example Programs

```
{ //create a new category and map merchants to it
      transactions = new Purchases(Date, Merchant, Amount, Memo);
      transactions.Add(10/10/2026, "Trader Joe's", 100, "weekly groceries");
      declare new category Groceries;
      declare new rule (transactions.Merchant = "Trader Joe's") as Groceries;
}
```

```
{ //create a new deduplicate rule
      transactions = new Purchases(Date, Merchant, Amount, Memo);
      //declare a new rule to make duplicates illegal
      declare new rule dedup(transactions.fields NOT EQUAL);
      //declare a new rule to make duplicates on a single key illegal
      declare new rule dedup(transactions.Merchant NOT EQUAL);
}
```

```
{ //load in csv data, create a price split and log it.
      //load data
      load "my_purchases" as nov_purchases(Date, Merchant, Amount, Memo);
      load "my_transactions" as nov_transactions(From, Amount, Method);
      //creates effective price to be only the amount I paid
      declare new split (nov_purchases.Merchant = "Al Forno") ->
nov_purchases.Amount - nov_transactions.Amount

      log nov_purchases //csv logging
}
```

```
{ //create new overlapping categories that will produce an error
      transactions = new Purchases(Date, Merchant, Amount, Memo);
      transactions.Add(10/10/2026, "Trader Joe's", 100, "weekly groceries");
      declare new category Groceries;
      declare new rule (transactions.Merchant = "Trader Joe's") as Groceries;
      //below produces an error
      declare new rule (transactions.Merchant = "Trader Joe's") as Shopping;
}
```

## Anything Else

I'm pretty passionate about being very careful about my own budgeting and keeping track of my spending. I think there's a lot of potential to create a language to help with this. Ideally, I would like to build this language to handle all of the budgeting logic, then have a web application consume the data it produces and present it in a format I can take advantage of, like pie charts, etc.
