# Posh-Games
A collection of really cool games written in Powershell

## Monopoly

Start a console game with two to four players (at least one human and up to
three computers). Dot-source the game script, then call the function:

```powershell
. .\Functions\Start-Monopoly.ps1
Start-Monopoly
```

Players start with $1,500. Buy properties, collect rent, and build houses or
hotels on complete color groups. The last player who has not gone bankrupt
wins. Both the Chance and Community Chest decks contain 16 shuffled cards.

## Chess

Start a console game for two players:

```powershell
. .\Functions\Start-Chess.ps1
Start-Chess
```

Enter moves using coordinate notation, such as `e2e4`. Pawn promotion is
optional in notation (`e7e8q`) or defaults to a queen. Use `help` for commands.

## Checkers

Start a console game for two players:

```powershell
. .\Functions\Start-Checkers.ps1
Start-Checkers
```

Enter moves using coordinate notation, such as `c3d4`. Captures are mandatory,
and players must complete a multi-jump before the turn changes.
