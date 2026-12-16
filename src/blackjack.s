;   File:           blackjack.s
;   Description:    Game logic for Blackjack over UART.
;   Author:         Nicolas Morosanu
;   Version:        1.0.0
;
;   Copyright (c) 2026 Nicolas Morosanu. Licensed under the MIT License.

.include "inc/memory.inc"
.include "inc/peripherals.inc"
.include "inc/utils.inc"

.feature string_escapes

.rodata
cards:  .byte 1, 2, 5, 4, 3, 6, 7, 8, 9, 10, 10, 10, 10             ;
        .byte 10, 10, 10, 5, 6, 8, 7, 4, 3, 9, 10, 2, 1             ;   The deck.
        .byte 1, 2, 10, 9, 3, 4, 7, 8, 6, 5, 10, 10, 10             ;   
        .byte 10, 10, 10, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1             ;

msg_init:
.asciiz "\n\rBLACKJACK GAME\n\rBoth you and the computer draw 2 cards at first.\n\rType 'h' to print the help panel.\n\r"

msg_invalid_request:
.asciiz "Invalid request. Type 'h' for help.\n\r"

msg_help:
.asciiz "HELP PANEL\n\r* d -> draw new card\n\r* s -> stay\n\r* q -> quit program\n\r" 

msg_stats:
.asciiz " * Computer's hand -> ???\n\r * Your hand       -> "

msg_results_part1:
.asciiz "+---------------+\n\r     RESULTS     \n\r       YOU - "

msg_results_part2:
.asciiz "\n\r  COMPUTER - "

msg_results_part3:
.asciiz "\n\r+---------------+\n\r"

msg_prompt:
.asciiz "\n\r[BLACKJACK] > "

msg_quit:
.asciiz "Quitting...\n\r"

msg_shuffling:
.asciiz "Shuffling cards...\n\r"

msg_cw_pb:
.asciiz "  Player busted\n\r"

msg_pw_cb:
.asciiz " Computer busted\n\r"

msg_pw:
.asciiz "    You WIN\n\r"

msg_pl:
.asciiz "    You LOST\n\r"

msg_tie:
.asciiz "  *    TIE    *\n\r"

.data
HAND_COMPUTER   =   $00     ;   Total value accumulated by the computer.
DRAWING_DONE    =   $01     ;   Signals wether both parties have stopped drawing and result calculation can start.
HAND_PLAYER     =   $02     ;   Total value accumulated by the player.
TMP0            =   $03
TMP1            =   $04
DECK_POS        =   $05     ;   Current position in the deck.
DECK_BASE       =   $06     ;   Starting address of the deck to be used.

.code
;   Initialization
.export _blackjack_init
_blackjack_init:
    lda     #<msg_init                                  ;
    sta     ZP_STRING_BUFFER                            ;
    lda     #>msg_init                                  ;       Print the initialization message.
    sta     ZP_STRING_BUFFER + 1                        ;
    jsr     _sys_uart_string_write
@MAINLOOP:
    stz     DRAWING_DONE                                ;       If DRAWING_DONE != 0 then calculate results.
    stz     DECK_POS                                    ;       Start from offset 0.

    jsr     _blackjack_deck_shuffle                     ;       Shuffle the deck.
                                                        ;       Here we could've used a prng to get a random index
                                                        ;   and check if that position was already visited. This implementation requires storing 0 at the positions
                                                        ;   visited to know wether we calculate another random index or update with the current one.

    lda     #0                                          ;
    jsr     _blackjack_draw                             ;       
    jsr     _blackjack_draw                             ;       Computer draws 2 cards.
    sta     HAND_COMPUTER                               ;

    lda     #0                                          ;
    jsr     _blackjack_draw                             ;       Player draws 2 cards.
    jsr     _blackjack_draw                             ;
    sta     HAND_PLAYER                                 ;

@loop:
    jsr     _blackjack_stats_print                      ;       Print stats.

@loop_action:                                           ;
    lda     IB_READY                                    ;       Wait for input buffer to be ready (IB_READY == 0).
    bne     @loop_action                                ;

    jsr     _blackjack_buffer_parse                     ;       Parse the input buffer.

    lda     DRAWING_DONE                                ;
    beq     @loop                                       ;       If DRAWING_DONE != 0 continue playing
    jsr     _blackjack_results                          ;       Else, check results and then restart the game.
    bra     @MAINLOOP                                   ;

;   Displays the results
_blackjack_results:
    clc                                                 ;
    lda     HAND_PLAYER                                 ;
    cmp     #22                                         ;
    bcs     @player_bust                                ;       If HAND_PLAYER >= 22 => player bust
    lda     HAND_COMPUTER                               ;
    cmp     #22                                         ;
    bcs     @computer_bust                              ;       If HAND_COMPUTER >= 22 => computer bust
    lda     HAND_PLAYER                                 ;
    cmp     HAND_COMPUTER                               ;
    bcc     @player_lost                                ;       If HAND_PLAYER < HAND_COMPUTER  => player lost.
    beq     @tie                                        ;       If HAND_PLAYER == HAND_COMPUTER => tie.
                                                        ;       Else                            => player won.
    lda     #<msg_pw                                    ;
    sta     ZP_STRING_BUFFER                            ;
    lda     #>msg_pw                                    ;       Player won message.
    sta     ZP_STRING_BUFFER + 1                        ;
    jsr     _sys_uart_string_write                      ;

    bra     @results                                    ;       Display results.

@player_bust:
    lda     #<msg_cw_pb
    sta     ZP_STRING_BUFFER
    lda     #>msg_cw_pb
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    bra     @results

@computer_bust:
    lda     #<msg_pw_cb
    sta     ZP_STRING_BUFFER
    lda     #>msg_pw_cb
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    bra     @results

@player_lost:
    lda     #<msg_pl
    sta     ZP_STRING_BUFFER
    lda     #>msg_pl
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    bra     @results

@tie:
    lda     #<msg_tie
    sta     ZP_STRING_BUFFER
    lda     #>msg_tie
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write

;       Print hands;
@results:
    lda     #<msg_results_part1
    sta     ZP_STRING_BUFFER
    lda     #>msg_results_part1
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    lda     HAND_PLAYER
    jsr     _sys_dec2str
    lda     #<DEC2STR
    sta     ZP_STRING_BUFFER
    lda     #>DEC2STR
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    lda     #<msg_results_part2             
    sta     ZP_STRING_BUFFER                
    lda     #>msg_results_part2             
    sta     ZP_STRING_BUFFER + 1            
    jsr     _sys_uart_string_write          
    lda     HAND_COMPUTER
    jsr     _sys_dec2str
    lda     #<DEC2STR
    sta     ZP_STRING_BUFFER
    lda     #>DEC2STR
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    lda     #<msg_results_part3
    sta     ZP_STRING_BUFFER
    lda     #>msg_results_part3
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write

    rts

;   Shuffles the deck using pseudo-random numbers generated using _sys_prng (LFSR).
_blackjack_deck_shuffle:
    pha
    phx
    phy

    lda     #<msg_shuffling                 ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_shuffling                 ;       Print "shuffling" message.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    lda     #<cards
    sta     TMP0
    lda     #>cards
    sta     TMP1

    ldy     #$00                            ;
@copy:                                      ;
    lda     (TMP0), Y                       ;
    sta     DECK_BASE, Y                    ;       Copy the deck from ROM to RAM.
    iny                                     ;
    cpy     #52                             ;
    bne     @copy                           ;

    ldx     #$01
@shuffle:
    txa                                     ;
    sta     PRNG_MOD                        ;       Generate a random number between 0 and X and use it as an index
    jsr     _sys_prng                       ;       to swap with the current position.
    tay                                     ;

    lda     DECK_BASE, Y                    ;
    sta     TMP0                            ;
    lda     DECK_BASE, X                    ;       Swap DECK_BASE[X] and DECK_BASE[Y].
    sta     DECK_BASE, Y                    ;
    lda     TMP0                            ;
    sta     DECK_BASE, X                    ;

    inx                                     ;
    cpx     #52                             ;
    bne     @shuffle                        ;       Loop until x == 52;
    
    ply
    plx
    pla

    rts

;   input buffer parsing logic
_blackjack_buffer_parse:
    pha

    lda     IB_BASE
    cmp     #'d'
    beq     @draw
    cmp     #'s'
    beq     @stay
    cmp     #'h'
    beq     @help
    cmp     #'q'
    beq     @quit

    lda     #<msg_invalid_request                   ;
    sta     ZP_STRING_BUFFER                        ;
    lda     #>msg_invalid_request                   ;       Print error.
    sta     ZP_STRING_BUFFER + 1                    ;
    jsr     _sys_uart_string_write                  ;

    bra     @end
@draw:                                              ;
    lda     HAND_PLAYER                             ;
    jsr     _blackjack_draw                         ;
    sta     HAND_PLAYER                             ;       Draw card for the player.
    cmp     #22                                     ;       If total exceeds 21, stay.
    bcs     @stay                                   ;
    bra     @end                                    ;
@stay:
    jsr     _blackjack_stay                         ;
    bra     @end                                    ;       Stay.
@help:
    jsr     _blackjack_help                         ;
    bra     @end                                    ;       Print help.
@quit: 
    jsr     _blackjack_quit                         ;       Quit.
@end:
    dec     IB_READY                                ;       IB_READY = xFF (input buffer can be read only once this way)
    pla
    rts

;   adds to A the value from the current position in the deck.
_blackjack_draw:
    phx

    ldx     DECK_POS
    cpx     #52
    bne     @continue
    stz     DECK_POS
    ldx     DECK_POS
@continue:
    clc
    adc     DECK_BASE, X
    inx
    stx     DECK_POS

    plx
    rts

;       When called, the computer starts drawing as long as its hand is less than 17.
;       Causes results calculation and the game to end.
_blackjack_stay:
    lda     HAND_COMPUTER
@loop:
    clc                                     ;
    cmp     #17                             ;
    bcs     @end                            ;       Draw as long as HAND_COMPUTER < 17.
    jsr     _blackjack_draw                 ;
    bra     @loop                           ;
@end:
    sta     HAND_COMPUTER                   ;
    dec     DRAWING_DONE                    ;       Store the result and check results.
    rts

;       Prints the current stats.
_blackjack_stats_print:
    lda     #<msg_stats                     ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_stats                     ;       Print the stats.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    lda     HAND_PLAYER                     ;
    jsr     _sys_dec2str                    ;
    lda     #<DEC2STR                       ;
    sta     ZP_STRING_BUFFER                ;       Convert HAND_PLAYER to ASCII printable characters and display them.
    lda     #>DEC2STR                       ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    lda     #<msg_prompt                    ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_prompt                    ;       Print the prompt.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;
    rts

;       Prints the help message.
_blackjack_help:
    lda     #<msg_help                      ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_help                      ;       Print the help message.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;
    rts

;       Quit
_blackjack_quit:
    lda     #<msg_quit                      ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_quit                      ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;       Print quitting message.

    dec     IB_READY                        ;       IB_READY = xFF (input buffer can be read only once this way)
    jmp     (HOME)                          ;       Jump HOME.
