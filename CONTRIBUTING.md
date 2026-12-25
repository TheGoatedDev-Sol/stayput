# Contributing

Stay Put is at the design stage, so finding a flaw in the rules is as useful as writing code.

## Good ways to help

- **Break the rules.** Find a way for a team or a buyer to cheat. Start with
  [Risks](docs/risks.md) and [Price check](docs/price-check.md).
- **Weigh in on an open question.** They are listed in [Open decisions](docs/open-decisions.md).
- **Improve the backtest.** Slow rugs are the biggest gap. See [Backtest](docs/backtest.md).
- **Extend the proofs.** See [Proofs](proofs/README.md).

## Issues and pull requests

- For an idea or an attack, open an issue. Describe the steps, who profits and roughly how much.
- For a change to the rules, open an issue first so it can be discussed.
- Pull requests that touch `proofs/` should pass `cd proofs && lake build`, with no `sorry`.
- If a rule changes, update the docs and proofs in the same pull request.

There is no token, sale or live program. Anyone claiming otherwise is not part of this project.

By contributing, you agree that your work is released under the [MIT License](LICENSE).
