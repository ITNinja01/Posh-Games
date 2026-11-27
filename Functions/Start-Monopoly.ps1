function Start-Monopoly {
<#
.SYNOPSIS
Starts a console game of Monopoly for up to four players.
.DESCRIPTION
Configure two to four total players, including up to three computer players. Players
move around the board, buy properties, collect rent, and try to avoid bankruptcy.
.NOTES
Developed by: ITNinja01
Date: 11-27-2026
Version: 1.0.0
#>

    function Read-MonopolyNumber {
        param (
            [string]$Prompt,
            [int]$Minimum,
            [int]$Maximum
        )

        while ($true) {
            $answer = Read-Host "$Prompt ($Minimum-$Maximum)"
            $number = 0
            if ([int]::TryParse($answer, [ref]$number) -and $number -ge $Minimum -and $number -le $Maximum) {
                return $number
            }
            Write-Host "Enter a whole number from $Minimum to $Maximum."
        }
    }

    function New-MonopolySpace {
        param (
            [string]$Name,
            [string]$Type,
            [int]$Price = 0,
            [string]$Color = '',
            [int[]]$Rents = @(),
            [int]$HouseCost = 0
        )

        return @{
            Name      = $Name
            Type      = $Type
            Price     = $Price
            Color     = $Color
            Rents     = $Rents
            HouseCost = $HouseCost
            Owner     = -1
            Houses    = 0
        }
    }

    function Get-MonopolyGroup {
        param ([string]$Color)

        return @($board | Where-Object { $_.Type -eq 'Property' -and $_.Color -eq $Color })
    }

    function Get-MonopolyCard {
        param ([string]$DeckName)

        $deck = $decks[$DeckName]
        if ($deck.Index -ge $deck.Cards.Count) {
            $deck.Cards = @($deck.AllCards | Where-Object { -not $_.Held } | Sort-Object { Get-Random })
            $deck.Index = 0
        }

        $card = $deck.Cards[$deck.Index]
        $deck.Index++
        return $card
    }

    function Get-MonopolyRent {
        param (
            [int]$OwnerIndex,
            [hashtable]$Space,
            [int]$DiceTotal,
            [int]$RentMultiplier = 1,
            [int]$UtilityRentMultiplier = 0
        )

        if ($Space.Type -eq 'Property') {
            $rent = $Space.Rents[$Space.Houses]
            if ($Space.Houses -eq 0) {
                $group = Get-MonopolyGroup $Space.Color
                $ownedCount = @($group | Where-Object { $_.Owner -eq $OwnerIndex }).Count
                if ($ownedCount -eq $group.Count) {
                    $rent *= 2
                }
            }
            return $rent
        }

        if ($Space.Type -eq 'Railroad') {
            $railroads = @($board | Where-Object { $_.Type -eq 'Railroad' -and $_.Owner -eq $OwnerIndex }).Count
            return [int](25 * [math]::Pow(2, ($railroads - 1)) * $RentMultiplier)
        }

        if ($Space.Type -eq 'Utility') {
            if ($UtilityRentMultiplier -gt 0) {
                return $UtilityRentMultiplier * $DiceTotal
            }
            $utilities = @($board | Where-Object { $_.Type -eq 'Utility' -and $_.Owner -eq $OwnerIndex }).Count
            if ($utilities -eq 2) {
                return 10 * $DiceTotal
            }
            return 4 * $DiceTotal
        }

        return 0
    }

    function Invoke-MonopolyPayment {
        param (
            [int]$PayerIndex,
            [int]$Amount,
            [int]$ReceiverIndex = -1
        )

        $payer = $players[$PayerIndex]
        if (-not $payer.Active) {
            return
        }

        while ($payer.Cash -lt $Amount) {
            $house = $board | Where-Object {
                $_.Owner -eq $PayerIndex -and $_.Type -eq 'Property' -and $_.Houses -gt 0
            } | Select-Object -First 1
            if ($null -eq $house) {
                break
            }
            $house.Houses--
            $proceeds = [int]($house.HouseCost / 2)
            $payer.Cash += $proceeds
            Write-Host "$($payer.Name) sells a building on $($house.Name) for $proceeds."
        }

        if ($payer.Cash -lt $Amount) {
            Write-Host "$($payer.Name) cannot pay $Amount and is bankrupt!"
            $payer.Cash = 0
            $payer.Active = $false
            foreach ($deckName in $payer.JailCardDecks) {
                $heldCard = $decks[$deckName].AllCards | Where-Object Held | Select-Object -First 1
                if ($null -ne $heldCard) {
                    $heldCard.Held = $false
                }
            }
            $payer.JailCardDecks = @()
            foreach ($space in $board) {
                if ($space.Owner -eq $PayerIndex) {
                    $space.Owner = -1
                    $space.Houses = 0
                }
            }
            return
        }

        $payer.Cash -= $Amount
        if ($ReceiverIndex -ge 0 -and $players[$ReceiverIndex].Active) {
            $players[$ReceiverIndex].Cash += $Amount
            Write-Host "$($payer.Name) pays $Amount to $($players[$ReceiverIndex].Name)."
        }
        else {
            Write-Host "$($payer.Name) pays $Amount to the bank."
        }
    }

    function Move-MonopolyPlayer {
        param (
            [int]$PlayerIndex,
            [int]$Steps,
            [bool]$CollectSalary = $true,
            [int]$DiceTotal = 0,
            [int]$RentMultiplier = 1,
            [int]$UtilityRentMultiplier = 0
        )

        $player = $players[$PlayerIndex]
        $oldPosition = $player.Position
        $newPosition = ($oldPosition + $Steps) % $board.Count
        if ($CollectSalary -and $Steps -ge 0 -and ($oldPosition + $Steps) -ge $board.Count) {
            $player.Cash += 200
            Write-Host "$($player.Name) passes GO and collects `$200."
        }
        $player.Position = $newPosition
        Write-Host "$($player.Name) lands on $($board[$newPosition].Name)."
        Resolve-MonopolyLanding -PlayerIndex $PlayerIndex -DiceTotal $DiceTotal -RentMultiplier $RentMultiplier -UtilityRentMultiplier $UtilityRentMultiplier
    }

    function Resolve-MonopolyLanding {
        param (
            [int]$PlayerIndex,
            [int]$DiceTotal,
            [int]$RentMultiplier = 1,
            [int]$UtilityRentMultiplier = 0
        )

        $player = $players[$PlayerIndex]
        if (-not $player.Active) {
            return
        }

        $space = $board[$player.Position]
        switch ($space.Type) {
            { $_ -in 'Property', 'Railroad', 'Utility' } {
                if ($space.Owner -eq -1) {
                    $shouldBuy = $false
                    if ($player.IsComputer) {
                        $shouldBuy = $player.Cash -ge ($space.Price + 100)
                    }
                    elseif ($player.Cash -ge $space.Price) {
                        $answer = Read-Host "Buy $($space.Name) for $($space.Price)? (Y/N)"
                        $shouldBuy = $answer -match '^(y|yes)$'
                    }

                    if ($shouldBuy -and $player.Cash -ge $space.Price) {
                        $player.Cash -= $space.Price
                        $space.Owner = $PlayerIndex
                        Write-Host "$($player.Name) buys $($space.Name) for $($space.Price)."
                    }
                    elseif (-not $player.IsComputer -and $player.Cash -ge $space.Price) {
                        Write-Host "$($player.Name) passes on $($space.Name)."
                    }
                    else {
                        Write-Host "$($player.Name) cannot afford $($space.Name)."
                    }
                }
                elseif ($space.Owner -ne $PlayerIndex) {
                    $rent = Get-MonopolyRent -OwnerIndex $space.Owner -Space $space -DiceTotal $DiceTotal -RentMultiplier $RentMultiplier -UtilityRentMultiplier $UtilityRentMultiplier
                    Write-Host "$($space.Name) is owned by $($players[$space.Owner].Name). Rent is $rent."
                    Invoke-MonopolyPayment -PayerIndex $PlayerIndex -Amount $rent -ReceiverIndex $space.Owner
                }
            }
            'Tax' {
                Invoke-MonopolyPayment -PayerIndex $PlayerIndex -Amount $space.Price
            }
            'GoToJail' {
                $player.Position = 10
                $player.JailTurns = 3
                Write-Host "$($player.Name) goes directly to Jail."
            }
            'Chance' {
                $card = Get-MonopolyCard -DeckName 'Chance'
                Invoke-MonopolyCard -PlayerIndex $PlayerIndex -Card $card -DiceTotal $DiceTotal -DeckName 'Chance'
            }
            'Community' {
                $card = Get-MonopolyCard -DeckName 'Community'
                Invoke-MonopolyCard -PlayerIndex $PlayerIndex -Card $card -DiceTotal $DiceTotal -DeckName 'Community'
            }
        }
    }

    function Invoke-MonopolyCard {
        param (
            [int]$PlayerIndex,
            [hashtable]$Card,
            [int]$DiceTotal,
            [string]$DeckName
        )

        $player = $players[$PlayerIndex]
        Write-Host "$($Card.Text)"
        switch ($Card.Action) {
            'Money' {
                if ($Card.Amount -ge 0) {
                    $player.Cash += $Card.Amount
                    Write-Host "$($player.Name) collects $($Card.Amount)."
                }
                else {
                    Invoke-MonopolyPayment -PayerIndex $PlayerIndex -Amount ([math]::Abs($Card.Amount))
                }
            }
            'Advance' {
                Move-MonopolyPlayer -PlayerIndex $PlayerIndex -Steps (($Card.Position - $player.Position + $board.Count) % $board.Count) -DiceTotal $DiceTotal
            }
            'Back' {
                Move-MonopolyPlayer -PlayerIndex $PlayerIndex -Steps $Card.Steps -CollectSalary $false -DiceTotal $DiceTotal
            }
            'Nearest' {
                $distance = 0
                for ($step = 1; $step -le $board.Count; $step++) {
                    $nextPosition = ($player.Position + $step) % $board.Count
                    if ($board[$nextPosition].Type -eq $Card.SpaceType) {
                        $distance = $step
                        break
                    }
                }
                Move-MonopolyPlayer -PlayerIndex $PlayerIndex -Steps $distance -DiceTotal $DiceTotal -RentMultiplier $Card.RentMultiplier -UtilityRentMultiplier $Card.UtilityRentMultiplier
            }
            'Jail' {
                $player.Position = 10
                $player.JailTurns = 3
                Write-Host "$($player.Name) goes directly to Jail."
            }
            'GetOut' {
                $Card.Held = $true
                $player.JailCardDecks += $DeckName
                Write-Host "$($player.Name) keeps this card to leave Jail later."
            }
            'Repairs' {
                $houses = 0
                $hotels = 0
                foreach ($ownedSpace in $board) {
                    if ($ownedSpace.Owner -eq $PlayerIndex -and $ownedSpace.Type -eq 'Property') {
                        if ($ownedSpace.Houses -eq 5) {
                            $hotels++
                        }
                        else {
                            $houses += $ownedSpace.Houses
                        }
                    }
                }
                $repairBill = ($houses * $Card.HouseCost) + ($hotels * $Card.HotelCost)
                if ($repairBill -gt 0) {
                    Write-Host "$($player.Name) owes $repairBill for property repairs."
                    Invoke-MonopolyPayment -PayerIndex $PlayerIndex -Amount $repairBill
                }
                else {
                    Write-Host "$($player.Name) has no buildings to repair."
                }
            }
            'Each' {
                for ($otherIndex = 0; $otherIndex -lt $players.Count; $otherIndex++) {
                    if ($otherIndex -ne $PlayerIndex -and $players[$otherIndex].Active) {
                        if ($Card.Amount -gt 0) {
                            Invoke-MonopolyPayment -PayerIndex $otherIndex -Amount $Card.Amount -ReceiverIndex $PlayerIndex
                        }
                        else {
                            Invoke-MonopolyPayment -PayerIndex $PlayerIndex -Amount ([math]::Abs($Card.Amount)) -ReceiverIndex $otherIndex
                        }
                    }
                }
            }
        }
    }

    function Show-MonopolyStatus {
        Write-Host ''
        Write-Host '--- Player standings ---'
        foreach ($standing in $players) {
            if ($standing.Active) {
                $owned = @($board | Where-Object { $_.Owner -eq $standing.Index } | ForEach-Object { $_.Name })
                $ownedText = if ($owned.Count -gt 0) { $owned -join ', ' } else { 'none' }
                Write-Host ('{0}: ${1}; position {2}; properties: {3}' -f $standing.Name, $standing.Cash, $board[$standing.Position].Name, $ownedText)
            }
            else {
                Write-Host "$($standing.Name): bankrupt"
            }
        }
        Write-Host ''
    }

    function Invoke-MonopolyBuild {
        param ([int]$PlayerIndex)

        $player = $players[$PlayerIndex]
        $buildable = @($board | Where-Object {
            if ($_.Type -ne 'Property' -or $_.Owner -ne $PlayerIndex -or $_.Houses -ge 5) {
                return $false
            }
            $group = Get-MonopolyGroup $_.Color
            return @($group | Where-Object { $_.Owner -eq $PlayerIndex }).Count -eq $group.Count
        })

        if ($buildable.Count -eq 0) {
            if (-not $player.IsComputer) {
                Write-Host 'You need a complete color group to build, and hotels are the maximum.'
            }
            return
        }

        if ($player.IsComputer) {
            $chosen = $buildable |
                Where-Object { $_.Houses -lt 5 -and $player.Cash -ge ($_.HouseCost + 250) } |
                Sort-Object Houses, Name |
                Select-Object -First 1
            if ($null -eq $chosen) {
                return
            }
        }
        else {
            for ($i = 0; $i -lt $buildable.Count; $i++) {
                Write-Host ("{0}. {1} (buildings: {2}, cost: {3})" -f ($i + 1), $buildable[$i].Name, $buildable[$i].Houses, $buildable[$i].HouseCost)
            }
            $choice = Read-MonopolyNumber -Prompt 'Choose a property to build on' -Minimum 1 -Maximum $buildable.Count
            $chosen = $buildable[$choice - 1]
        }

        if ($player.Cash -lt $chosen.HouseCost) {
            Write-Host "$($player.Name) does not have enough money to build."
            return
        }
        $player.Cash -= $chosen.HouseCost
        $chosen.Houses++
        $buildingName = if ($chosen.Houses -eq 5) { 'a hotel' } else { 'a house' }
        Write-Host "$($player.Name) builds $buildingName on $($chosen.Name) for $($chosen.HouseCost)."
    }

    $board = @(
        (New-MonopolySpace 'GO' 'Go')
        (New-MonopolySpace 'Mediterranean Avenue' 'Property' 60 'Brown' @(2, 10, 30, 90, 160, 250) 50)
        (New-MonopolySpace 'Community Chest' 'Community')
        (New-MonopolySpace 'Baltic Avenue' 'Property' 60 'Brown' @(4, 20, 60, 180, 320, 450) 50)
        (New-MonopolySpace 'Income Tax' 'Tax' 200)
        (New-MonopolySpace 'Reading Railroad' 'Railroad' 200)
        (New-MonopolySpace 'Oriental Avenue' 'Property' 100 'Light Blue' @(6, 30, 90, 270, 400, 550) 50)
        (New-MonopolySpace 'Chance' 'Chance')
        (New-MonopolySpace 'Vermont Avenue' 'Property' 100 'Light Blue' @(6, 30, 90, 270, 400, 550) 50)
        (New-MonopolySpace 'Connecticut Avenue' 'Property' 120 'Light Blue' @(8, 40, 100, 300, 450, 600) 50)
        (New-MonopolySpace 'Jail / Just Visiting' 'Jail')
        (New-MonopolySpace 'St. Charles Place' 'Property' 140 'Pink' @(10, 50, 150, 450, 625, 750) 100)
        (New-MonopolySpace 'Electric Company' 'Utility' 150)
        (New-MonopolySpace 'States Avenue' 'Property' 140 'Pink' @(10, 50, 150, 450, 625, 750) 100)
        (New-MonopolySpace 'Virginia Avenue' 'Property' 160 'Pink' @(12, 60, 180, 500, 700, 900) 100)
        (New-MonopolySpace 'Pennsylvania Railroad' 'Railroad' 200)
        (New-MonopolySpace 'St. James Place' 'Property' 180 'Orange' @(14, 70, 200, 550, 750, 950) 100)
        (New-MonopolySpace 'Community Chest' 'Community')
        (New-MonopolySpace 'Tennessee Avenue' 'Property' 180 'Orange' @(14, 70, 200, 550, 750, 950) 100)
        (New-MonopolySpace 'New York Avenue' 'Property' 200 'Orange' @(16, 80, 220, 600, 800, 1000) 100)
        (New-MonopolySpace 'Free Parking' 'FreeParking')
        (New-MonopolySpace 'Kentucky Avenue' 'Property' 220 'Red' @(18, 90, 250, 700, 875, 1050) 150)
        (New-MonopolySpace 'Chance' 'Chance')
        (New-MonopolySpace 'Indiana Avenue' 'Property' 220 'Red' @(18, 90, 250, 700, 875, 1050) 150)
        (New-MonopolySpace 'Illinois Avenue' 'Property' 240 'Red' @(20, 100, 300, 750, 925, 1100) 150)
        (New-MonopolySpace 'B. & O. Railroad' 'Railroad' 200)
        (New-MonopolySpace 'Atlantic Avenue' 'Property' 260 'Yellow' @(22, 110, 330, 800, 975, 1150) 150)
        (New-MonopolySpace 'Ventnor Avenue' 'Property' 260 'Yellow' @(22, 110, 330, 800, 975, 1150) 150)
        (New-MonopolySpace 'Water Works' 'Utility' 150)
        (New-MonopolySpace 'Marvin Gardens' 'Property' 280 'Yellow' @(24, 120, 360, 850, 1025, 1200) 150)
        (New-MonopolySpace 'Go To Jail' 'GoToJail')
        (New-MonopolySpace 'Pacific Avenue' 'Property' 300 'Green' @(26, 130, 390, 900, 1100, 1275) 200)
        (New-MonopolySpace 'North Carolina Avenue' 'Property' 300 'Green' @(26, 130, 390, 900, 1100, 1275) 200)
        (New-MonopolySpace 'Community Chest' 'Community')
        (New-MonopolySpace 'Pennsylvania Avenue' 'Property' 320 'Green' @(28, 150, 450, 1000, 1200, 1400) 200)
        (New-MonopolySpace 'Short Line' 'Railroad' 200)
        (New-MonopolySpace 'Chance' 'Chance')
        (New-MonopolySpace 'Park Place' 'Property' 350 'Dark Blue' @(35, 175, 500, 1100, 1300, 1500) 200)
        (New-MonopolySpace 'Luxury Tax' 'Tax' 100)
        (New-MonopolySpace 'Boardwalk' 'Property' 400 'Dark Blue' @(50, 200, 600, 1400, 1700, 2000) 200)
    )

    $chanceCards = @(
        @{ Text = 'Advance to GO and collect $200.'; Action = 'Advance'; Position = 0 }
        @{ Text = 'Advance to Illinois Avenue.'; Action = 'Advance'; Position = 24 }
        @{ Text = 'Advance to St. Charles Place.'; Action = 'Advance'; Position = 11 }
        @{ Text = 'Advance to the nearest utility; rent is ten times the dice roll.'; Action = 'Nearest'; SpaceType = 'Utility'; UtilityRentMultiplier = 10; RentMultiplier = 1 }
        @{ Text = 'Advance to the nearest railroad; rent is doubled if it is owned.'; Action = 'Nearest'; SpaceType = 'Railroad'; UtilityRentMultiplier = 0; RentMultiplier = 2 }
        @{ Text = 'Advance to the nearest railroad; rent is doubled if it is owned.'; Action = 'Nearest'; SpaceType = 'Railroad'; UtilityRentMultiplier = 0; RentMultiplier = 2 }
        @{ Text = 'Collect a $50 bank dividend.'; Action = 'Money'; Amount = 50 }
        @{ Text = 'Keep this card; use it to leave Jail without paying.'; Action = 'GetOut'; Held = $false }
        @{ Text = 'Move back three spaces.'; Action = 'Back'; Steps = -3 }
        @{ Text = 'Go directly to Jail.'; Action = 'Jail' }
        @{ Text = 'Pay $25 for each house and $100 for each hotel.'; Action = 'Repairs'; HouseCost = 25; HotelCost = 100 }
        @{ Text = 'Pay a $15 tax.'; Action = 'Money'; Amount = -15 }
        @{ Text = 'Advance to Reading Railroad.'; Action = 'Advance'; Position = 5 }
        @{ Text = 'Pay each other player $50.'; Action = 'Each'; Amount = -50 }
        @{ Text = 'Advance to Boardwalk.'; Action = 'Advance'; Position = 39 }
        @{ Text = 'Collect $150 from a matured building loan.'; Action = 'Money'; Amount = 150 }
    )
    $communityCards = @(
        @{ Text = 'Advance to GO and collect $200.'; Action = 'Advance'; Position = 0 }
        @{ Text = 'A bank correction adds $200 to your account.'; Action = 'Money'; Amount = 200 }
        @{ Text = 'Pay a $50 medical bill.'; Action = 'Money'; Amount = -50 }
        @{ Text = 'Collect $50 from a stock sale.'; Action = 'Money'; Amount = 50 }
        @{ Text = 'Keep this card; use it to leave Jail without paying.'; Action = 'GetOut'; Held = $false }
        @{ Text = 'Go directly to Jail.'; Action = 'Jail' }
        @{ Text = 'Collect $100 from your holiday fund.'; Action = 'Money'; Amount = 100 }
        @{ Text = 'Collect a $20 tax refund.'; Action = 'Money'; Amount = 20 }
        @{ Text = 'Collect $10 from each other player.'; Action = 'Each'; Amount = 10 }
        @{ Text = 'Collect $100 from a life insurance policy.'; Action = 'Money'; Amount = 100 }
        @{ Text = 'Pay a $100 hospital bill.'; Action = 'Money'; Amount = -100 }
        @{ Text = 'Pay $50 in school fees.'; Action = 'Money'; Amount = -50 }
        @{ Text = 'Collect a $25 consulting fee.'; Action = 'Money'; Amount = 25 }
        @{ Text = 'Pay $40 per house and $115 per hotel for street repairs.'; Action = 'Repairs'; HouseCost = 40; HotelCost = 115 }
        @{ Text = 'Collect $10 for winning a beauty contest.'; Action = 'Money'; Amount = 10 }
        @{ Text = 'Collect a $100 inheritance.'; Action = 'Money'; Amount = 100 }
    )
    $decks = @{
        Chance = @{
            AllCards = @($chanceCards)
            Cards = @($chanceCards | Sort-Object { Get-Random })
            Index = 0
        }
        Community = @{
            AllCards = @($communityCards)
            Cards = @($communityCards | Sort-Object { Get-Random })
            Index = 0
        }
    }

    Write-Host 'Welcome to Monopoly!'
    $humanCount = Read-MonopolyNumber -Prompt 'Number of human players' -Minimum 1 -Maximum 4
    $maximumComputers = [math]::Min(3, 4 - $humanCount)
    $minimumComputers = if ($humanCount -eq 1) { 1 } else { 0 }
    $computerCount = Read-MonopolyNumber -Prompt 'Number of computer players' -Minimum $minimumComputers -Maximum $maximumComputers

    $players = @()
    for ($i = 0; $i -lt $humanCount; $i++) {
        $name = Read-Host "Name for human player $($i + 1)"
        if ([string]::IsNullOrWhiteSpace($name)) {
            $name = "Player $($i + 1)"
        }
        $players += [pscustomobject]@{
            Index = $players.Count
            Name = $name
            IsComputer = $false
            Cash = 1500
            Position = 0
            JailTurns = 0
            JailCardDecks = @()
            Active = $true
        }
    }
    for ($i = 0; $i -lt $computerCount; $i++) {
        $players += [pscustomobject]@{
            Index = $players.Count
            Name = "Computer $($i + 1)"
            IsComputer = $true
            Cash = 1500
            Position = 0
            JailTurns = 0
            JailCardDecks = @()
            Active = $true
        }
    }

    $finished = $false
    while (@($players | Where-Object Active).Count -gt 1 -and -not $finished) {
        foreach ($player in $players) {
            if (-not $player.Active -or $finished) {
                continue
            }

            Show-MonopolyStatus
            if (-not $player.IsComputer) {
                while ($true) {
                    Write-Host "$($player.Name)'s turn. Cash: $($player.Cash)"
                    Write-Host '1. Roll dice  2. Build  3. View standings  4. Quit'
                    $choice = Read-MonopolyNumber -Prompt 'Choose an action' -Minimum 1 -Maximum 4
                    if ($choice -eq 2) {
                        Invoke-MonopolyBuild -PlayerIndex $player.Index
                    }
                    elseif ($choice -eq 3) {
                        Show-MonopolyStatus
                    }
                    elseif ($choice -eq 4) {
                        $finished = $true
                        break
                    }
                    else {
                        break
                    }
                }
                if ($finished) {
                    break
                }
            }
            else {
                Invoke-MonopolyBuild -PlayerIndex $player.Index
            }

            if ($player.JailTurns -gt 0) {
                if ($player.JailCardDecks.Count -gt 0) {
                    $useCard = $player.IsComputer
                    if (-not $player.IsComputer) {
                        $answer = Read-Host 'Use a get-out-of-jail card? (Y/N)'
                        $useCard = $answer -match '^(y|yes)$'
                    }
                    if ($useCard) {
                        $deckName = $player.JailCardDecks[0]
                        $player.JailCardDecks = @($player.JailCardDecks | Select-Object -Skip 1)
                        $heldCard = $decks[$deckName].AllCards | Where-Object Held | Select-Object -First 1
                        $heldCard.Held = $false
                        $player.JailTurns = 0
                        Write-Host "$($player.Name) uses a get-out-of-jail card."
                    }
                }

                if ($player.JailTurns -gt 0) {
                    $leaveJail = $false
                    if ($player.IsComputer) {
                        $leaveJail = $player.Cash -ge 150
                    }
                    else {
                        $answer = Read-Host "You are in Jail. Pay `$50 to leave? (Y/N)"
                        $leaveJail = $answer -match '^(y|yes)$'
                    }

                    if ($leaveJail -and $player.Cash -ge 50) {
                        Invoke-MonopolyPayment -PayerIndex $player.Index -Amount 50
                        $player.JailTurns = 0
                    }
                    else {
                        $dieOne = Get-Random -Minimum 1 -Maximum 7
                        $dieTwo = Get-Random -Minimum 1 -Maximum 7
                        Write-Host "$($player.Name) rolls $dieOne and $dieTwo while trying to get out of Jail."
                        if ($dieOne -eq $dieTwo) {
                            $player.JailTurns = 0
                            $total = $dieOne + $dieTwo
                            Move-MonopolyPlayer -PlayerIndex $player.Index -Steps $total -DiceTotal $total
                            if ($player.IsComputer -and $player.Active) {
                                Invoke-MonopolyBuild -PlayerIndex $player.Index
                            }
                        }
                        else {
                            $player.JailTurns--
                            if ($player.JailTurns -eq 0) {
                                Write-Host "$($player.Name) has served three turns and must pay `$50."
                                Invoke-MonopolyPayment -PayerIndex $player.Index -Amount 50
                            }
                        }
                        continue
                    }
                    if (-not $player.Active) {
                        continue
                    }
                }
                if (-not $player.Active) {
                    continue
                }
            }

            $doubleCount = 0
            $rollAgain = $true
            while ($rollAgain -and $player.Active) {
                $dieOne = Get-Random -Minimum 1 -Maximum 7
                $dieTwo = Get-Random -Minimum 1 -Maximum 7
                $total = $dieOne + $dieTwo
                Write-Host "$($player.Name) rolls $dieOne and $dieTwo (total $total)."

                if ($dieOne -eq $dieTwo) {
                    $doubleCount++
                    if ($doubleCount -eq 3) {
                        $player.Position = 10
                        $player.JailTurns = 3
                        Write-Host "$($player.Name) rolled doubles three times and goes to Jail."
                        break
                    }
                }
                else {
                    $rollAgain = $false
                }

                Move-MonopolyPlayer -PlayerIndex $player.Index -Steps $total -DiceTotal $total
                if (-not $player.Active) {
                    break
                }
                if ($player.JailTurns -gt 0) {
                    $rollAgain = $false
                    break
                }
                if ($player.IsComputer) {
                    Invoke-MonopolyBuild -PlayerIndex $player.Index
                }
                else {
                    while ($player.Active) {
                        $answer = Read-Host 'Build on a complete color group? (Y/N)'
                        if ($answer -notmatch '^(y|yes)$') {
                            break
                        }
                        $beforeCash = $player.Cash
                        Invoke-MonopolyBuild -PlayerIndex $player.Index
                        if ($player.Cash -eq $beforeCash) {
                            break
                        }
                    }
                }
            }
        }
    }

    if (-not $finished) {
        $winner = $players | Where-Object Active | Select-Object -First 1
        if ($null -ne $winner) {
            Write-Host "Game over! $($winner.Name) wins with $($winner.Cash)."
        }
    }
    else {
        Write-Host 'Game ended.'
    }
}