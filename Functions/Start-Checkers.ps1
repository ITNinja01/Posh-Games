function Start-Checkers {
<#
.SYNOPSIS
Starts a two-player console game of American checkers.
.DESCRIPTION
Enter moves using coordinate notation, such as c3d4. Captures are mandatory.
When a capture creates another capture, continue the jump with its destination
square plus an endpoint, such as d6f8. Use help, board, resign, or quit.
.NOTES
Developed by: ITNinja01
Date: 11-27-2026
Version: 1.0.0
#>

    function ConvertFrom-CheckersSquare {
        param ([string]$Square)

        if ($Square -notmatch '^[a-h][1-8]$') {
            return $null
        }

        return @{
            Row = 8 - [int]$Square[1].ToString()
            Col = [int][char]$Square[0].ToString().ToLower()[0] - [int][char]'a'
        }
    }

    function ConvertTo-CheckersSquare {
        param ([int]$Row, [int]$Col)

        return "{0}{1}" -f ([char]([int][char]'a' + $Col)), (8 - $Row)
    }

    function Test-CheckersInsideBoard {
        param ([int]$Row, [int]$Col)
        return ($Row -ge 0 -and $Row -le 7 -and $Col -ge 0 -and $Col -le 7)
    }

    function Get-CheckersDirections {
        param (
            [string]$Color,
            [bool]$IsKing
        )

        if ($IsKing) {
            return @(-1, 1)
        }
        if ($Color -eq 'White') {
            return @(-1)
        }
        return @(1)
    }

    function Get-CheckersJumps {
        param (
            [int]$Row,
            [int]$Col,
            [string]$Color
        )

        $piece = $board[$Row][$Col]
        if ($null -eq $piece) {
            return @()
        }

        $jumps = @()
        foreach ($rowDirection in @(Get-CheckersDirections -Color $piece.Color -IsKing $piece.IsKing)) {
            foreach ($colDirection in @(-1, 1)) {
                $middleRow = $Row + $rowDirection
                $middleCol = $Col + $colDirection
                $destinationRow = $Row + (2 * $rowDirection)
                $destinationCol = $Col + (2 * $colDirection)
                if (-not (Test-CheckersInsideBoard $destinationRow $destinationCol)) {
                    continue
                }

                $middle = $board[$middleRow][$middleCol]
                $destination = $board[$destinationRow][$destinationCol]
                if ($null -ne $middle -and $middle.Color -ne $Color -and $null -eq $destination) {
                    $jumps += @{
                        From = @{ Row = $Row; Col = $Col }
                        To = @{ Row = $destinationRow; Col = $destinationCol }
                        Captured = @{ Row = $middleRow; Col = $middleCol }
                    }
                }
            }
        }
        return @($jumps)
    }

    function Get-CheckersMoves {
        param (
            [string]$Color,
            [int]$OnlyRow = -1,
            [int]$OnlyCol = -1
        )

        $jumps = @()
        $plainMoves = @()
        $rows = if ($OnlyRow -ge 0) { @($OnlyRow) } else { 0..7 }
        $cols = if ($OnlyCol -ge 0) { @($OnlyCol) } else { 0..7 }

        foreach ($row in $rows) {
            foreach ($col in $cols) {
                $piece = $board[$row][$col]
                if ($null -eq $piece -or $piece.Color -ne $Color) {
                    continue
                }

                $pieceJumps = @(Get-CheckersJumps -Row $row -Col $col -Color $Color)
                $jumps += $pieceJumps

                foreach ($rowDirection in @(Get-CheckersDirections -Color $piece.Color -IsKing $piece.IsKing)) {
                    foreach ($colDirection in @(-1, 1)) {
                        $destinationRow = $row + $rowDirection
                        $destinationCol = $col + $colDirection
                        if ((Test-CheckersInsideBoard $destinationRow $destinationCol) -and
                            ($null -eq $board[$destinationRow][$destinationCol])) {
                            $plainMoves += @{
                                From = @{ Row = $row; Col = $col }
                                To = @{ Row = $destinationRow; Col = $destinationCol }
                                Captured = $null
                            }
                        }
                    }
                }
            }
        }

        if ($jumps.Count -gt 0) {
            return @($jumps)
        }
        return @($plainMoves)
    }

    function Invoke-CheckersMove {
        param ([hashtable]$Move)

        $piece = $board[$Move.From.Row][$Move.From.Col]
        $board[$Move.From.Row][$Move.From.Col] = $null
        $board[$Move.To.Row][$Move.To.Col] = $piece

        if ($null -ne $Move.Captured) {
            $board[$Move.Captured.Row][$Move.Captured.Col] = $null
        }

        if ($piece.Color -eq 'White' -and $Move.To.Row -eq 0) {
            $piece.IsKing = $true
        }
        elseif ($piece.Color -eq 'Black' -and $Move.To.Row -eq 7) {
            $piece.IsKing = $true
        }
    }

    function Show-CheckersBoard {
        Write-Host ''
        Write-Host '    a  b  c  d  e  f  g  h'
        for ($row = 0; $row -lt 8; $row++) {
            $cells = @()
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -eq $piece) {
                    $cells += if (($row + $col) % 2 -eq 0) { ' .' } else { '  ' }
                }
                else {
                    $symbol = if ($piece.IsKing) {
                        if ($piece.Color -eq 'White') { 'w' } else { 'W' }
                    }
                    else {
                        if ($piece.Color -eq 'White') { 'x' } else { 'X' }
                    }
                    $cells += " $symbol"
                }
            }
            Write-Host ("{0}   {1}" -f (8 - $row), ($cells -join ''))
        }
        Write-Host '    a  b  c  d  e  f  g  h'
        Write-Host 'x/w = White, X/W = Black; w/W = kings'
    }

    $board = for ($row = 0; $row -lt 8; $row++) {
        $line = for ($col = 0; $col -lt 8; $col++) {
            $null
        }
        ,$line
    }

    for ($row = 0; $row -lt 3; $row++) {
        for ($col = 0; $col -lt 8; $col++) {
            if (($row + $col) % 2 -eq 1) {
                $board[$row][$col] = @{ Color = 'Black'; IsKing = $false }
            }
        }
    }
    for ($row = 5; $row -lt 8; $row++) {
        for ($col = 0; $col -lt 8; $col++) {
            if (($row + $col) % 2 -eq 1) {
                $board[$row][$col] = @{ Color = 'White'; IsKing = $false }
            }
        }
    }

    $turn = 'White'
    $quietMoves = 0
    $continuedJump = $null

    Write-Host 'Checkers'
    Write-Host 'Enter moves like c3d4. Captures are mandatory.'
    Write-Host 'Commands: help, board, resign, quit.'

    while ($true) {
        Show-CheckersBoard

        $whiteCount = 0
        $blackCount = 0
        for ($row = 0; $row -lt 8; $row++) {
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -ne $piece) {
                    if ($piece.Color -eq 'White') { $whiteCount++ } else { $blackCount++ }
                }
            }
        }
        if ($whiteCount -eq 0) {
            Write-Host 'Black wins!'
            break
        }
        if ($blackCount -eq 0) {
            Write-Host 'White wins!'
            break
        }

        if ($quietMoves -ge 40) {
            Write-Host 'Draw by 40 move rule.'
            break
        }

        if ($null -ne $continuedJump) {
            $legalMoves = @(Get-CheckersMoves -Color $turn -OnlyRow $continuedJump.Row -OnlyCol $continuedJump.Col)
            if ($legalMoves.Count -eq 0 -or $null -eq $legalMoves[0].Captured) {
                $continuedJump = $null
                $turn = if ($turn -eq 'White') { 'Black' } else { 'White' }
                continue
            }
            $prompt = "$turn jump continuation"
        }
        else {
            $legalMoves = @(Get-CheckersMoves -Color $turn)
            if ($legalMoves.Count -eq 0) {
                $winner = if ($turn -eq 'White') { 'Black' } else { 'White' }
                Write-Host "$turn has no legal moves. $winner wins!"
                break
            }
            $hasCapture = $null -ne $legalMoves[0].Captured
            $prompt = "$turn move"
        }

        $answer = Read-Host $prompt
        $answer = $answer.Trim().ToLower()
        if ($answer -match '^board$') {
            continue
        }
        if ($answer -match '^help$') {
            Write-Host 'Enter a move as from-square plus to-square, for example c3d4.'
            Write-Host 'Jumps are mandatory. Continue a jump with its next destination.'
            Write-Host 'Commands: board, help, resign, quit.'
            continue
        }
        if ($answer -match '^resign$') {
            $winner = if ($turn -eq 'White') { 'Black' } else { 'White' }
            Write-Host "$turn resigns. $winner wins!"
            break
        }
        if ($answer -match '^quit$') {
            Write-Host 'Game ended.'
            break
        }
        if ($answer -notmatch '^([a-h][1-8])([a-h][1-8])$') {
            Write-Host 'Invalid format. Use a move like c3d4.'
            continue
        }

        $from = ConvertFrom-CheckersSquare $Matches[1]
        $to = ConvertFrom-CheckersSquare $Matches[2]
        $matchingMove = $null
        foreach ($candidate in $legalMoves) {
            if (($candidate.From.Row -eq $from.Row) -and ($candidate.From.Col -eq $from.Col) -and
                ($candidate.To.Row -eq $to.Row) -and ($candidate.To.Col -eq $to.Col)) {
                $matchingMove = $candidate
                break
            }
        }

        if ($null -eq $matchingMove) {
            if ($null -ne $continuedJump) {
                Write-Host 'Continue the jump from the current square.'
            }
            elseif ($hasCapture) {
                Write-Host 'A capture is available and must be taken.'
            }
            else {
                Write-Host 'Illegal move.'
            }
            continue
        }

        $pieceBeforeMove = $board[$matchingMove.From.Row][$matchingMove.From.Col]
        $wasKingBeforeMove = $pieceBeforeMove.IsKing
        Invoke-CheckersMove -Move $matchingMove
        if ($null -ne $matchingMove.Captured) {
            $quietMoves = 0
            $nextJumps = @(Get-CheckersJumps -Row $matchingMove.To.Row -Col $matchingMove.To.Col -Color $turn)
            $piece = $board[$matchingMove.To.Row][$matchingMove.To.Col]
            $crowned = (-not $wasKingBeforeMove -and
                (($piece.Color -eq 'White' -and $matchingMove.To.Row -eq 0) -or
                 ($piece.Color -eq 'Black' -and $matchingMove.To.Row -eq 7)))
            if (($nextJumps.Count -gt 0) -and (-not $crowned)) {
                $continuedJump = @{ Row = $matchingMove.To.Row; Col = $matchingMove.To.Col }
            }
            else {
                $continuedJump = $null
                $turn = if ($turn -eq 'White') { 'Black' } else { 'White' }
            }
        }
        else {
            $quietMoves++
            $continuedJump = $null
            $turn = if ($turn -eq 'White') { 'Black' } else { 'White' }
        }
    }
}