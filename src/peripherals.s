;   File:           peripherals.s
;   Description:    A collection of subroutines for managing the system's peripherals.
;   Author:         Nicolas Morosanu
;   Version:        1.0.0
;
;   Copyright (c) 2026 Nicolas Morosanu. Licensed under the MIT License.

.include    "./inc/memory.inc"

.code

;       Initialization and configuration of the attached peripherals
;       Will need additional tweaking according to what new peripherals are installed.
.export _sys_peripherals_config
_sys_peripherals_config:
    ;       =================
    ;       VIA CONFIGURATION
    ;       =================
    lda     #$FF
    sta     VIA_DDRA            ;
    sta     VIA_DDRB            ;   PORTA and PORTB full output
    sta     VIA_PORTA
    sta     VIA_PORTB

    ;       ==================
    ;       ACIA CONFIGURATION
    ;       ==================
    stz     ACIA_STATUS         ;   soft reset

    lda     #$10                ;
    sta     ACIA_CONTROL        ;   1 stop bit, 8-bit word, 115200bps

    lda     #$09                ;
    sta     ACIA_COMMAND        ;   

    ;       ==================
    ;       LCD INITIALIZATION
    ;           (DISABLED)
    ;       ==================
    ;jsr     _lcd_init

    rts

;       Initialization sequence for the LCD (4-bit, no cursor)
.export _sys_lcd_init
_sys_lcd_init:

    jsr     _sys_lcd_delay
    lda     #$33                    ;
    jsr     _sys_lcd_command        ;
    lda     #$32                    ;
    jsr     _sys_lcd_command        ;
    lda     #$28                    ;
    jsr     _sys_lcd_command        ;
    lda     #$0C                    ;
    jsr     _sys_lcd_command        ;
    lda     #$06                    ;
    jsr     _sys_lcd_command        ;
    lda     #$01                    ;
    jsr     _sys_lcd_command        ;
    lda     #$80                    ;
    jsr     _sys_lcd_command        ;

    rts

;       Software delay for the LCD
.export     _sys_lcd_delay
_sys_lcd_delay:   
    sei
    ldx     #$FF
@dx:
    dex
    bne     @dx
    cli
    rts

;       Clear the LCD.
.export _sys_lcd_clear
_sys_lcd_clear:
    sei
    pha
    lda     #$01
    jsr     _sys_lcd_command
    lda     #$80
    jsr     _sys_lcd_command
    pla
    cli
    rts

;       Sends a command to the LCD
.export _sys_lcd_command
_sys_lcd_command:
    sei
    ;       Send high byte.
    pha

    and     #$F0
    ora     #$08
    sta     VIA_PORTB
    jsr     _sys_lcd_delay
    and     #$F0
    sta     VIA_PORTB
    jsr     _sys_lcd_delay

    ;       Send low byte.
    pla
    pha

    rol
    rol
    rol
    rol
    and     #$F0
    ora     #$08
    sta     VIA_PORTB
    jsr     _sys_lcd_delay
    and     #$F0
    sta     VIA_PORTB
    jsr     _sys_lcd_delay

    pla
    cli

    rts

;       Sends a byte be displayed to the LCD
.export _sys_lcd_byte_write
_sys_lcd_byte_write:
    sei
    ;       Send high byte.
    pha

    and     #$F0
    ora     #$0C
    sta     VIA_PORTB
    jsr     _sys_lcd_delay
    and     #$F4
    sta     VIA_PORTB
    jsr     _sys_lcd_delay

    ;       Send low byte.
    pla
    pha

    rol
    rol
    rol
    rol
    and     #$F0
    ora     #$0C
    sta     VIA_PORTB
    jsr     _sys_lcd_delay
    and     #$F4
    sta     VIA_PORTB
    jsr     _sys_lcd_delay

    pla
    cli

    rts

;       Writes the string whose address is stored in ZP_STRING_BUFFER, to the LCD
.export _sys_lcd_string_write
_sys_lcd_string_write:  
    sei
    ldy     #$00
@loop:      lda     (ZP_STRING_BUFFER), y
    beq     @end

    jsr     _sys_lcd_byte_write
    iny

    bra     @loop

@end:       
    cli
    rts

;       Prints a new line
.export _sys_uart_newline
_sys_uart_newline:
    sei
    pha
    lda     #$0D                        ;
    jsr     _sys_uart_byte_write        ;       Send CR.
    lda     #$0A                        ;
    jsr     _sys_uart_byte_write        ;       Send LF.
    pla
    cli
    rts

;       Waits for one byte from ACIA.
.export _sys_uart_byte_read
_sys_uart_byte_read:
    sei
    pha
@poll:
    lda     ACIA_STATUS
    bit     #$08
    beq     @poll

    lda     ACIA_DATA
    cli
    rts

;       Writes a byte to ACIA
.export _sys_uart_byte_write
_sys_uart_byte_write:   
    sei
    sta     ACIA_DATA
    pha
    lda     #$80
@b0:
    dec
    bne     @b0
    pla
    cli
    rts

;       Writes the string whose address is stored in ZP_STRING_BUFFER, to the ACIA
.export _sys_uart_string_write
_sys_uart_string_write:
    sei
    ldy     #$00
@loop:      
    lda     (ZP_STRING_BUFFER), y
    beq     @end
    sta     ACIA_DATA
    lda     #$80
@b0:
    dec
    bne     @b0
    iny
    bra     @loop
@end:       
    cli
    rts

;       ACIA IRQ
.export     acia_irq
acia_irq:   
@poll:                                  ;
    lda     ACIA_STATUS                 ;
    bit     #$08                        ;       Poll until the byte is valid.
    beq     @poll                       ;
    lda     ACIA_DATA                   ;

    ldx     IB_IDX                      ;
    sta     IB_BASE, x                  ;       Store the recieved character in the input buffer.

    cmp     #$0D                        ;
    beq     @CR                         ;       CR?

    cmp     #$7F                        ;
    beq     @DEL                        ;
    cmp     #$08                        ;       DEL sau BS?
    beq     @DEL                        ;

    jsr     _sys_uart_byte_write        ;       Write back the recieved character.
    inx                                 ;       Increment the input buffer index.
    bra     @end                        ;       End IRQ.

@CR:                                    ;
    jsr     _sys_uart_byte_write        ;       Send CR.
    lda     #$0A                        ;
    jsr     _sys_uart_byte_write        ;       Send LF.

    ldx     #$00                        ;       Reset the input buffer index.
    stx     IB_IDX_LEN                  ;       Store the index pointing at the end of the input buffer.
    stz     IB_READY                    ;       Input buffer can be read by the running program.
@DEL:
    txa                                 ;
    beq     @end                        ;       if IB_IDX == 0  =>  End IRQ.
    dex                                 ;

    lda     #$08                        ;
    jsr     _sys_uart_byte_write        ;       Send BS.
    lda     #$20                        ;
    jsr     _sys_uart_byte_write        ;       Send ' '.
    lda     #$08                        ;   
    jsr     _sys_uart_byte_write        ;       Send BS.
@end:
    stx     IB_IDX

    rts

.export     via_irq
via_irq:    
    pha
    pla
    rts
