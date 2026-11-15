;   File:           word_guesser.s
;   Description:    Game logic for WordGuesser over UART.
;   Author:         Nicolas Morosanu
;   Version:        1.0.0
;
;   Copyright (c) 2026 Nicolas Morosanu. Licensed under the MIT License.


.include "inc/memory.inc"
.include "inc/peripherals.inc"
.include "inc/utils.inc"

.feature string_escapes

.rodata
msg_init:
.asciiz "\n\rWORD GUESSER\n\rWords must be written in uppercase!\n\r\n\rType 'h' to reveal the help panel.\n\r"

msg_prompt:
.asciiz "\n\r[WORDGUESSER] > "

msg_lives:
.asciiz "\n\rLives:       "

msg_hidden_word:
.asciiz "\n\rHidden word: "

msg_help:
.asciiz "\n\rHELP PANEL\n\rWhen asked for input, type the character you'd like to check for and then press enter.\n\rThe only valid characters are A-Z (uppercase only).\n\rNo special characters allowed.\n\r"

msg_win:
.asciiz "\n\rYou guessed right!\n\r"

msg_invalid_request:
.asciiz "Invalid request. Type 'h' for help.\n\r"

msg_lose:
.asciiz "\n\rYou failed to guess the word.\n\r"

msg_quit:
.asciiz "\n\rQuitting.\n\r"

;       Words
w0: .asciiz "PROCESSOR"
w1: .asciiz "GALAXY"
w2: .asciiz "PARTICLE"
w3: .asciiz "NATURE"
w4: .asciiz "AIRPLANE"
w5: .asciiz "AMPIERDUTAVERISIBANI"
w6: .asciiz "NATURE"
w7: .asciiz "LINUX"

;       Word pointer table
words:
.word   w0
.word   w1
.word   w2
.word   w3
.word   w4
.word   w5
.word   w6
.word   w7

.data
LIVES               =   $00     ;   Lives.
BUFFER              =   $01     ;   One characater buffer.
WORD_PTR            =   $02     ;   [$02, $03] ptr for the chosen word.
WORD_HIDDEN_PTR     =   $04     ;   [$04, $05] ptr for the hidden word.

.code
.global _word_guesser_init
;   Initialization.
_word_guesser_init:
    lda     #<msg_init
    sta     ZP_STRING_BUFFER
    lda     #>msg_init
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
MAINLOOP:

    ;       Reset variables
    lda     #5
    sta     LIVES

    ;       Generate a random index for the word pointer table.
    lda     #7
    sta     PRNG_MOD
    jsr     _sys_prng
    asl
    tax
    lda     words, X
    sta     WORD_PTR
    lda     words + 1, X
    sta     WORD_PTR + 1

    lda     #5
    sta     PRNG_MOD

    ;       Starting location for the buffer (ZERO PAGE).
    lda     #$06
    sta     WORD_HIDDEN_PTR
    lda     #$00
    sta     WORD_HIDDEN_PTR + 1

    jsr     word_guesser_word_buffer_load           ;       Load the word into the buffer.

@loop:
    jsr     word_guesser_status_print               ;       Print stats.

@loop_buffer:                                       ;
    lda     IB_READY                                ;       Wait for input buffer to be ready.
    bne     @loop_buffer                            ;

    jsr     word_guesser_buffer_parse
    lda     LIVES                                   ;
    beq     @lose                                   ;       If LIVES == 0 => player lost.

    jsr     word_guesser_strcmp                     ;
    beq     @win                                    ;       If all characters were uncovered => player win.
    bra     @loop                                   ;       Restart game.

@lose:
    lda     #<msg_lose
    sta     ZP_STRING_BUFFER
    lda     #>msg_lose
    sta     ZP_STRING_BUFFER + 1
    jsr     _sys_uart_string_write
    bra     MAINLOOP

@win:
    lda     #<msg_win                
    sta     ZP_STRING_BUFFER         
    lda     #>msg_win                
    sta     ZP_STRING_BUFFER + 1     
    jsr     _sys_uart_string_write   
    bra     MAINLOOP

;   Compares WORD_PTR and WORD_HIDDEN_PTR and returns with A = 1 if they don't match.
;   If they match, A = 0.
word_guesser_strcmp:
    ldy     #0

@loop:
    lda     (WORD_PTR), Y
    beq     @end

    cmp     (WORD_HIDDEN_PTR), Y
    bne     @ne

    iny
    bne     @loop
@ne:
    lda     #1
    rts

@end:
    lda     #0
    rts

;   Loads the chosen word into the buffer and picks a random position to show the initial character.
word_guesser_word_buffer_load:
    pha
    phy

    ldy     #0
@loop:
    lda     (WORD_PTR), Y                   ;
    beq     @end                            ;       Loop until WORD_PTR[Y] reaches the end.
    
    lda     #'_'                            ;
    sta     (WORD_HIDDEN_PTR), Y            ;       WORD_HIDDEN_PTR[Y] = '_';
    iny                                     ;
    bne     @loop                           ;

@end:
    lda     #0                              ;   
    sta     (WORD_HIDDEN_PTR), Y            ;       WORD_HIDDEN_PTR[END] = 0;

    jsr     _sys_prng                       ;
    tay                                     ;       Reveal one random character in the hidden word.
    lda     (WORD_PTR), Y                   ;
    sta     (WORD_HIDDEN_PTR), Y            ;

    ply
    pla

    rts

;   Searches the character and if it exists in the chosen word it displays it in the hidden one.
word_guesser_character_search:
    pha
    phx
    phy
    
    ldx     #0
    ldy     #0
@loop:
    lda     (WORD_PTR), Y                   ;
    beq     @lives_check                    ;       If  WORD_PTR[Y] == 0 => decrement LIVES if character wasn't found

    cmp     BUFFER                          ;
    bne     @skip                           ;       If WORD_PTR[Y] == BUFFER => copy WORD_PTR[Y] to WORD_HIDDEN_PTR[Y]
    ldx     #1                              ;
    sta     (WORD_HIDDEN_PTR), Y            ;

@skip:
    iny
    bne     @loop

@lives_check:                               ;
    txa                                     ;       If X == 0   =>  decrement LIVES
    bne     @end                            ;       Else        =>  continue
    dec     LIVES                           ;

@end:
    ply
    plx
    pla

    rts

;   Input buffer parsing logic.
word_guesser_buffer_parse:
    lda     IB_BASE                         ;
    sta     BUFFER                          ;       BUFFER = IB_BASE
    tax

    cmp     #'A'                            ;
    bcc     @continue                       ;       if (A < 'A') check command.
    cmp     #91                             ;
    bcs     @continue                       ;       if (A > 'Z') check command.

    jsr     word_guesser_character_search   ;       Search for the character in the hidden word.
    bra     @end
@continue:
    txa
    cmp     #'q'
    beq     @quit
    cmp     #'h'
    beq     @help

    bra     @error
@quit:  
    jsr     word_guesser_quit
    bra     @end
@help:  
    jsr     word_guesser_help
    bra     @end
@error:
    jsr     word_guesser_error
@end:
    dec     IB_READY
    rts

;   Print current status
word_guesser_status_print:
    pha

    lda     #<msg_lives                     ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_lives                     ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;
    lda     LIVES                           ;
    jsr     _sys_dec2str                    ;
    lda     #<DEC2STR                       ;
    sta     ZP_STRING_BUFFER                ;       Convert LIVES to ASCII printable characters and display them.
    lda     #>DEC2STR                       ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    lda     #<msg_hidden_word               ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_hidden_word               ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;       Print the hidden word.
    lda     WORD_HIDDEN_PTR                 ;
    sta     ZP_STRING_BUFFER                ;
    lda     WORD_HIDDEN_PTR + 1             ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    lda     #<msg_prompt                    ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_prompt                    ;       Print the prompt.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    pla

    rts

;       Print help message.
word_guesser_help:
    lda     #<msg_help                      ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_help                      ;       Print the help message.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    rts

;       Print error message.
word_guesser_error:
    lda     #<msg_invalid_request           ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_invalid_request           ;       Print the error message.
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    rts

;       Quit.
word_guesser_quit:
    lda     #<msg_quit                      ;
    sta     ZP_STRING_BUFFER                ;
    lda     #>msg_quit                      ;
    sta     ZP_STRING_BUFFER + 1            ;
    jsr     _sys_uart_string_write          ;

    dec     IB_READY                        ;       IB_READY = xFF (input buffer can be read only once this way)
    jmp     (HOME)                          ;       Jump HOME.

    rts
