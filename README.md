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
