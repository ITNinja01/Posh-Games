function Start-Chess {
<#
.SYNOPSIS
Starts a two-player console game of chess.
.DESCRIPTION
Enter moves using coordinate notation, such as e2e4. The game validates
piece movement and enforces check, checkmate, stalemate, castling,
en passant, pawn promotion, and the fifty-move rule.
.NOTES
Developed by: ITNinja01
Date: 11-27-2026
Version: 1.0.0
#>

    function New-ChessPiece {
        param (
            [ValidateSet('K', 'Q', 'R', 'B', 'N', 'P')]
            [string]$Type,
            [ValidateSet('White', 'Black')]
            [string]$Color
        )

        return @{
            Type     = $Type
            Color    = $Color
            HasMoved = $false
        }
    }

    function ConvertFrom-ChessSquare {
        param ([string]$Square)

        if ($Square -notmatch '^[a-h][1-8]$') {
            return $null
        }

        return @{
            Row = 8 - [int]$Square[1].ToString()
            Col = [int][char]$Square[0].ToString().ToLower()[0] - [int][char]'a'
        }
    }

    function ConvertTo-ChessSquare {
        param ([int]$Row, [int]$Col)

        if ($Row -lt 0 -or $Row -gt 7 -or $Col -lt 0 -or $Col -gt 7) {
            return $null
        }

        return "{0}{1}" -f ([char]([int][char]'a' + $Col)), (8 - $Row)
    }

    function Test-ChessInsideBoard {
        param ([int]$Row, [int]$Col)

        return ($Row -ge 0 -and $Row -le 7 -and $Col -ge 0 -and $Col -le 7)
    }

    function Get-ChessPieceAt {
        param ([int]$Row, [int]$Col)

        if (-not (Test-ChessInsideBoard $Row $Col)) {
            return $null
        }
        return $board[$Row][$Col]
    }

    function Get-ChessCloneBoard {
        $clone = for ($row = 0; $row -lt 8; $row++) {
            $line = for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -eq $piece) {
                    $null
                }
                else {
                    @{
                        Type     = $piece.Type
                        Color    = $piece.Color
                        HasMoved = $piece.HasMoved
                    }
                }
            }
            ,$line
        }
        return $clone
    }

    function Test-ChessSquareAttacked {
        param (
            [int]$Row,
            [int]$Col,
            [string]$ByColor
        )

        $pawnRow = $Row + $(if ($ByColor -eq 'White') { 1 } else { -1 })
        foreach ($colOffset in @(-1, 1)) {
            $pawnCol = $Col + $colOffset
            if (Test-ChessInsideBoard $pawnRow $pawnCol) {
                $piece = $board[$pawnRow][$pawnCol]
                if ($null -ne $piece -and $piece.Color -eq $ByColor -and $piece.Type -eq 'P') {
                    return $true
                }
            }
        }

        foreach ($offset in @(
            @{R=-2; C=-1}, @{R=-2; C=1}, @{R=-1; C=-2}, @{R=-1; C=2},
            @{R=1; C=-2}, @{R=1; C=2}, @{R=2; C=-1}, @{R=2; C=1}
        )) {
            $r = $Row + $offset.R
            $c = $Col + $offset.C
            if (Test-ChessInsideBoard $r $c) {
                $piece = $board[$r][$c]
                if ($null -ne $piece -and $piece.Color -eq $ByColor -and $piece.Type -eq 'N') {
                    return $true
                }
            }
        }

        foreach ($direction in @(@(-1,0), @(1,0), @(0,-1), @(0,1))) {
            $r = $Row + $direction[0]
            $c = $Col + $direction[1]
            while (Test-ChessInsideBoard $r $c) {
                $piece = $board[$r][$c]
                if ($null -ne $piece) {
                    if ($piece.Color -eq $ByColor -and $piece.Type -in @('R', 'Q')) {
                        return $true
                    }
                    break
                }
                $r += $direction[0]
                $c += $direction[1]
            }
        }

        foreach ($direction in @(@(-1,-1), @(-1,1), @(1,-1), @(1,1))) {
            $r = $Row + $direction[0]
            $c = $Col + $direction[1]
            while (Test-ChessInsideBoard $r $c) {
                $piece = $board[$r][$c]
                if ($null -ne $piece) {
                    if ($piece.Color -eq $ByColor -and $piece.Type -in @('B', 'Q')) {
                        return $true
                    }
                    break
                }
                $r += $direction[0]
                $c += $direction[1]
            }
        }

        foreach ($rowOffset in @(-1, 0, 1)) {
            foreach ($colOffset in @(-1, 0, 1)) {
                if ($rowOffset -eq 0 -and $colOffset -eq 0) {
                    continue
                }
                $r = $Row + $rowOffset
                $c = $Col + $colOffset
                if (Test-ChessInsideBoard $r $c) {
                    $piece = $board[$r][$c]
                    if ($null -ne $piece -and $piece.Color -eq $ByColor -and $piece.Type -eq 'K') {
                        return $true
                    }
                }
            }
        }

        return $false
    }

    function Find-ChessKing {
        param ([string]$Color)

        for ($row = 0; $row -lt 8; $row++) {
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -ne $piece -and $piece.Color -eq $Color -and $piece.Type -eq 'K') {
                    return @{ Row = $row; Col = $col }
                }
            }
        }
        return $null
    }

    function Test-ChessInCheck {
        param ([string]$Color)

        $king = Find-ChessKing $Color
        if ($null -eq $king) {
            return $true
        }
        $enemy = if ($Color -eq 'White') { 'Black' } else { 'White' }
        return Test-ChessSquareAttacked -Row $king.Row -Col $king.Col -ByColor $enemy
    }

    function Get-ChessPseudoMoves {
        param ([int]$Row, [int]$Col)

        $piece = $board[$Row][$Col]
        if ($null -eq $piece) {
            return @()
        }

        $moves = @()

        switch ($piece.Type) {
            'P' {
                $direction = if ($piece.Color -eq 'White') { -1 } else { 1 }
                $startRow = if ($piece.Color -eq 'White') { 6 } else { 1 }
                $promotionRow = if ($piece.Color -eq 'White') { 0 } else { 7 }
                $r = $Row + $direction
                if (Test-ChessInsideBoard $r $Col -and $null -eq $board[$r][$Col]) {
                    $special = if ($r -eq $promotionRow) { 'Promotion' } else { '' }
                    $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $Col }; CaptureType = ''; Special = $special }
                    $r2 = $Row + (2 * $direction)
                    if ($Row -eq $startRow -and $null -eq $board[$r2][$Col]) {
                        $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r2; Col = $Col }; CaptureType = ''; Special = 'PawnDouble' }
                    }
                }
                foreach ($colOffset in @(-1, 1)) {
                    $r = $Row + $direction
                    $c = $Col + $colOffset
                    if (Test-ChessInsideBoard $r $c) {
                        $target = $board[$r][$c]
                        if ($null -ne $target -and $target.Color -ne $piece.Color -and $target.Type -ne 'K') {
                            $special = if ($r -eq $promotionRow) { 'Promotion' } else { '' }
                            $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = $target.Type; Special = $special }
                        }
                        elseif ($null -ne $script:enPassantTarget -and
                            $script:enPassantTarget.Row -eq $r -and
                            $script:enPassantTarget.Col -eq $c) {
                            $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = 'P'; Special = 'EnPassant' }
                        }
                    }
                }
            }
            'N' {
                foreach ($offset in @(
                    @{R=-2; C=-1}, @{R=-2; C=1}, @{R=-1; C=-2}, @{R=-1; C=2},
                    @{R=1; C=-2}, @{R=1; C=2}, @{R=2; C=-1}, @{R=2; C=1}
                )) {
                    $r = $Row + $offset.R
                    $c = $Col + $offset.C
                    if (Test-ChessInsideBoard $r $c) {
                        $target = $board[$r][$c]
                        if ($null -eq $target) {
                            $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = ''; Special = '' }
                        }
                        elseif ($target.Color -ne $piece.Color -and $target.Type -ne 'K') {
                            $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = $target.Type; Special = '' }
                        }
                    }
                }
            }
            { $_ -in @('B', 'R', 'Q') } {
                $directions = @()
                if ($piece.Type -in @('B', 'Q')) {
                    $directions += @(@(-1,-1), @(-1,1), @(1,-1), @(1,1))
                }
                if ($piece.Type -in @('R', 'Q')) {
                    $directions += @(@(-1,0), @(1,0), @(0,-1), @(0,1))
                }
                foreach ($direction in $directions) {
                    $r = $Row + $direction[0]
                    $c = $Col + $direction[1]
                    while (Test-ChessInsideBoard $r $c) {
                        $target = $board[$r][$c]
                        if ($null -eq $target) {
                            $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = ''; Special = '' }
                        }
                        else {
                            if ($target.Color -ne $piece.Color -and $target.Type -ne 'K') {
                                $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = $target.Type; Special = '' }
                            }
                            break
                        }
                        $r += $direction[0]
                        $c += $direction[1]
                    }
                }
            }
            'K' {
                foreach ($rowOffset in @(-1, 0, 1)) {
                    foreach ($colOffset in @(-1, 0, 1)) {
                        if ($rowOffset -eq 0 -and $colOffset -eq 0) {
                            continue
                        }
                        $r = $Row + $rowOffset
                        $c = $Col + $colOffset
                        if (Test-ChessInsideBoard $r $c) {
                            $target = $board[$r][$c]
                            if ($null -eq $target -or ($target.Color -ne $piece.Color -and $target.Type -ne 'K')) {
                                $captureType = if ($null -eq $target) { '' } else { $target.Type }
                                $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $r; Col = $c }; CaptureType = $captureType; Special = '' }
                            }
                        }
                    }
                }

                if (-not $piece.HasMoved -and -not (Test-ChessInCheck $piece.Color)) {
                    $enemy = if ($piece.Color -eq 'White') { 'Black' } else { 'White' }
                    foreach ($side in @('Kingside', 'Queenside')) {
                        $c1 = if ($side -eq 'Kingside') { 5 } else { 3 }
                        $c2 = if ($side -eq 'Kingside') { 6 } else { 2 }
                        $rookCol = if ($side -eq 'Kingside') { 7 } else { 0 }
                        $rook = $board[$Row][$rookCol]
                        if ($null -ne $rook -and $rook.Type -eq 'R' -and $rook.Color -eq $piece.Color -and -not $rook.HasMoved) {
                            $clear = $true
                            if ($side -eq 'Queenside') {
                                foreach ($c in 1..3) {
                                    if ($null -ne $board[$Row][$c]) { $clear = $false }
                                }
                            }
                            else {
                                foreach ($c in 5..6) {
                                    if ($null -ne $board[$Row][$c]) { $clear = $false }
                                }
                            }
                            if ($clear -and
                                -not (Test-ChessSquareAttacked -Row $Row -Col $c1 -ByColor $enemy) -and
                                -not (Test-ChessSquareAttacked -Row $Row -Col $c2 -ByColor $enemy)) {
                                $moves += @{ From = @{ Row = $Row; Col = $Col }; To = @{ Row = $Row; Col = $c2 }; CaptureType = ''; Special = "Castle$side" }
                            }
                        }
                    }
                }
            }
        }

        return @($moves)
    }

    function Copy-ChessMoveBoard {
        param ([hashtable]$Move)

        $savedBoard = $board
        $board = Get-ChessCloneBoard
        $piece = $board[$Move.From.Row][$Move.From.Col]
        $board[$Move.From.Row][$Move.From.Col] = $null
        $board[$Move.To.Row][$Move.To.Col] = $piece
        if ($Move.Special -eq 'EnPassant') {
            $board[$Move.From.Row][$Move.To.Col] = $null
        }
        elseif ($Move.Special -like 'Castle*') {
            $rookFromCol = if ($Move.Special -eq 'CastleKingside') { 7 } else { 0 }
            $rookToCol = if ($Move.Special -eq 'CastleKingside') { 5 } else { 3 }
            $board[$Move.From.Row][$rookToCol] = $board[$Move.From.Row][$rookFromCol]
            $board[$Move.From.Row][$rookFromCol] = $null
        }
        $board
        $board = $savedBoard
    }

    function Test-ChessMoveLeavesKingSafe {
        param ([hashtable]$Move)

        $movingPiece = $board[$Move.From.Row][$Move.From.Col]
        $savedBoard = $board
        $board = Get-ChessCloneBoard
        $piece = $board[$Move.From.Row][$Move.From.Col]
        $piece.HasMoved = $true
        $board[$Move.From.Row][$Move.From.Col] = $null
        $board[$Move.To.Row][$Move.To.Col] = $piece

        if ($Move.Special -eq 'EnPassant') {
            $board[$Move.From.Row][$Move.To.Col] = $null
        }
        elseif ($Move.Special -like 'Castle*') {
            $rookFromCol = if ($Move.Special -eq 'CastleKingside') { 7 } else { 0 }
            $rookToCol = if ($Move.Special -eq 'CastleKingside') { 5 } else { 3 }
            $board[$Move.From.Row][$rookToCol] = $board[$Move.From.Row][$rookFromCol]
            $board[$Move.From.Row][$rookFromCol] = $null
            if ($null -ne $board[$Move.From.Row][$rookToCol]) {
                $board[$Move.From.Row][$rookToCol].HasMoved = $true
            }
        }

        $safe = -not (Test-ChessInCheck $movingPiece.Color)
        $board = $savedBoard
        return $safe
    }

    function Get-ChessLegalMoves {
        param ([string]$Color)

        $legal = @()
        for ($row = 0; $row -lt 8; $row++) {
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -ne $piece -and $piece.Color -eq $Color) {
                    foreach ($move in @(Get-ChessPseudoMoves -Row $row -Col $col)) {
                        if (Test-ChessMoveLeavesKingSafe $move) {
                            $legal += $move
                        }
                    }
                }
            }
        }
        return @($legal)
    }

    function Invoke-ChessMove {
        param (
            [hashtable]$Move,
            [string]$Promotion = 'Q'
        )

        $piece = $board[$Move.From.Row][$Move.From.Col]
        $captured = $board[$Move.To.Row][$Move.To.Col]
        $piece.HasMoved = $true
        $board[$Move.From.Row][$Move.From.Col] = $null
        $board[$Move.To.Row][$Move.To.Col] = $piece

        if ($Move.Special -eq 'EnPassant') {
            $captured = $board[$Move.From.Row][$Move.To.Col]
            $board[$Move.From.Row][$Move.To.Col] = $null
        }
        elseif ($Move.Special -like 'Castle*') {
            $rookFromCol = if ($Move.Special -eq 'CastleKingside') { 7 } else { 0 }
            $rookToCol = if ($Move.Special -eq 'CastleKingside') { 5 } else { 3 }
            $rook = $board[$Move.From.Row][$rookFromCol]
            $rook.HasMoved = $true
            $board[$Move.From.Row][$rookToCol] = $rook
            $board[$Move.From.Row][$rookFromCol] = $null
        }

        if ($Move.Special -eq 'Promotion') {
            $piece.Type = $Promotion.ToUpper()
        }

        $script:enPassantTarget = $null
        if ($Move.Special -eq 'PawnDouble') {
            $script:enPassantTarget = @{
                Row = ($Move.From.Row + $Move.To.Row) / 2
                Col = $Move.From.Col
            }
        }

        return $captured
    }

    function Show-ChessBoard {
        Write-Host ''
        Write-Host '    a  b  c  d  e  f  g  h'
        for ($row = 0; $row -lt 8; $row++) {
            $rank = 8 - $row
            $cells = @()
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -eq $piece) {
                    $cells += if (($row + $col) % 2 -eq 0) { ' .' } else { '  ' }
                }
                else {
                    $symbol = $piece.Type
                    if ($piece.Color -eq 'White') { $symbol = $symbol.ToLower() }
                    $cells += " $symbol"
                }
            }
            Write-Host ("{0}   {1}" -f $rank, ($cells -join ''))
        }
        Write-Host '    a  b  c  d  e  f  g  h'
        Write-Host 'Uppercase = Black, lowercase = White'
    }

    function Get-ChessPositionKey {
        param ([string]$Turn)

        $positions = for ($row = 0; $row -lt 8; $row++) {
            $rank = ''
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -eq $piece) {
                    $rank += '.'
                }
                else {
                    $prefix = if ($piece.Color -eq 'White') { 'w' } else { 'b' }
                    $rank += "$prefix$($piece.Type)"
                }
            }
            $rank
        }
        $ep = if ($null -eq $script:enPassantTarget) { '-' } else {
            ConvertTo-ChessSquare -Row $script:enPassantTarget.Row -Col $script:enPassantTarget.Col
        }
        return "$($positions -join '/')/$Turn/$ep"
    }

    function Test-ChessInsufficientMaterial {
        $pieces = @()
        for ($row = 0; $row -lt 8; $row++) {
            for ($col = 0; $col -lt 8; $col++) {
                $piece = $board[$row][$col]
                if ($null -ne $piece -and $piece.Type -ne 'K') {
                    $pieces += $piece
                }
            }
        }

        if ($pieces.Count -eq 0) {
            return $true
        }
        if ($pieces.Count -eq 1 -and $pieces[0].Type -in @('B', 'N')) {
            return $true
        }
        if ($pieces.Count -eq 2 -and $pieces[0].Type -eq 'B' -and $pieces[1].Type -eq 'B') {
            $bishopSquares = @()
            for ($row = 0; $row -lt 8; $row++) {
                for ($col = 0; $col -lt 8; $col++) {
                    $piece = $board[$row][$col]
                    if ($null -ne $piece -and $piece.Type -eq 'B') {
                        $bishopSquares += (($row + $col) % 2)
                    }
                }
            }
            if ($bishopSquares[0] -eq $bishopSquares[1]) {
                return $true
            }
        }
        return $false
    }

    $board = for ($row = 0; $row -lt 8; $row++) {
        $line = for ($col = 0; $col -lt 8; $col++) {
            $null
        }
        ,$line
    }

    $backRank = @('R', 'N', 'B', 'Q', 'K', 'B', 'N', 'R')
    for ($col = 0; $col -lt 8; $col++) {
        $board[0][$col] = New-ChessPiece -Type $backRank[$col] -Color 'Black'
        $board[1][$col] = New-ChessPiece -Type 'P' -Color 'Black'
        $board[6][$col] = New-ChessPiece -Type 'P' -Color 'White'
        $board[7][$col] = New-ChessPiece -Type $backRank[$col] -Color 'White'
    }

    $script:enPassantTarget = $null
    $turn = 'White'
    $halfMoveClock = 0
    $positionCounts = @{}
    $initialPositionKey = Get-ChessPositionKey $turn
    $positionCounts[$initialPositionKey] = 1

    Write-Host 'Chess'
    Write-Host 'Enter moves like e2e4. Commands: help, board, resign, quit.'

    while ($true) {
        Show-ChessBoard
        $inCheck = Test-ChessInCheck $turn
        $legalMoves = @(Get-ChessLegalMoves $turn)

        if ($legalMoves.Count -eq 0) {
            if ($inCheck) {
                $winner = if ($turn -eq 'White') { 'Black' } else { 'White' }
                Write-Host "Checkmate! $winner wins."
            }
            else {
                Write-Host 'Stalemate! The game is a draw.'
            }
            break
        }

        if (Test-ChessInsufficientMaterial) {
            Write-Host 'Draw by insufficient material.'
            break
        }

        if ($halfMoveClock -ge 100) {
            Write-Host 'Draw by the fifty-move rule.'
            break
        }

        if ($inCheck) {
            Write-Host "$turn is in check."
        }

        $answer = Read-Host "$turn move"
        $answer = $answer.Trim()
        if ($answer -match '^board$') {
            continue
        }
        if ($answer -match '^help$') {
            Write-Host 'Enter a move as from-square plus to-square, for example e2e4.'
            Write-Host 'For promotion, use e7e8q (q, r, b, or n).'
            Write-Host 'Commands: board, help, resign, quit.'
            continue
        }
        if ($answer -match '^resign$') {
            $winner = if ($turn -eq 'White') { 'Black' } else { 'White' }
            Write-Host "$turn resigns. $winner wins."
            break
        }
        if ($answer -match '^quit$') {
            Write-Host 'Game ended.'
            break
        }

        $promotion = 'Q'
        if ($answer -match '^([a-h][1-8])([a-h][1-8])([qrbn])?$') {
            $fromSquare = $Matches[1]
            $toSquare = $Matches[2]
            if ($Matches[3]) { $promotion = $Matches[3].ToUpper() }
        }
        else {
            Write-Host 'Invalid format. Use a move like e2e4.'
            continue
        }

        $from = ConvertFrom-ChessSquare $fromSquare
        $to = ConvertFrom-ChessSquare $toSquare
        $piece = $board[$from.Row][$from.Col]
        if ($null -eq $piece -or $piece.Color -ne $turn) {
            Write-Host "That square does not contain a $turn piece."
            continue
        }

        $move = $null
        foreach ($candidate in $legalMoves) {
            if ($candidate.From.Row -eq $from.Row -and $candidate.From.Col -eq $from.Col -and
                $candidate.To.Row -eq $to.Row -and $candidate.To.Col -eq $to.Col) {
                if ($candidate.Special -ne 'Promotion' -or $promotion -in @('Q', 'R', 'B', 'N')) {
                    $move = $candidate
                    break
                }
            }
        }

        if ($null -eq $move) {
            Write-Host 'Illegal move.'
            continue
        }

        $captured = Invoke-ChessMove -Move $move -Promotion $promotion
        if ($null -ne $captured -or $piece.Type -eq 'P') {
            $halfMoveClock = 0
        }
        else {
            $halfMoveClock++
        }

        $turn = if ($turn -eq 'White') { 'Black' } else { 'White' }
        $positionKey = Get-ChessPositionKey $turn
        if (-not $positionCounts.ContainsKey($positionKey)) {
            $positionCounts[$positionKey] = 0
        }
        $positionCounts[$positionKey]++
        if ($positionCounts[$positionKey] -ge 3) {
            Show-ChessBoard
            Write-Host 'Draw by threefold repetition.'
            break
        }
    }
}
