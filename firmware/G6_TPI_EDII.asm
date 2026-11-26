;*******************************************************************************
; @file G6_TPI_EDII.asm
;
; @brief Sistema Embebido de Control Térmico para Incubación Bacteriológica.
;
; @details El sistema monitorea la temperatura (LM35 en AN0) y la apertura de 
; puerta (LDR en AN1). Controla un actuador térmico (Bang-Bang) mediante un opto
; (RE0) y posee alarmas jerárquicas (LEDs y Buzzer). Se interactúa mediante
; una Máquina de Estados (FSM) controlada por 3 pulsadores con pull-up interno
; (RB0, RB1, RB2) mostrando datos en 4 displays 7-Seg multiplexados por TMR0.
;
; @author G6_TPI_EDII
;
; @date 18/06/2026
;
; @version 5.7
;*******************************************************************************

;===============================================================================
; DIRECTIVAS DE INCLUSIÓN
;===============================================================================
    LIST p=16f887
    #include "p16f887.inc"
    errorlevel -302

;===============================================================================
; CONFIGURACIÓN GENERAL DEL MCU
;===============================================================================
    __CONFIG _CONFIG1, _FOSC_XT & _WDTE_OFF & _PWRTE_ON & _MCLRE_ON & _CP_OFF & _CPD_OFF & _BOREN_OFF & _IESO_OFF & _FCMEN_OFF & _LVP_OFF
    __CONFIG _CONFIG2, _BOR4V_BOR40V & _WRT_OFF

;===============================================================================
; DEFINICIÓN DE VARIABLES
;===============================================================================
;--- Mapeo de Hardware (Pines y Periféricos) ---
#DEFINE BTN_CELSIUS     PORTB, 0
#DEFINE BTN_FAHRENHEIT  PORTB, 1
#DEFINE BTN_LUX         PORTB, 2
#DEFINE LED_VERDE       PORTA, 2
#DEFINE LED_ROJO        PORTA, 3
#DEFINE BUZZER          PORTA, 4
#DEFINE OPTO_CALEF      PORTE, 0

;--- Memoria Compartida (Accesible desde cualquier Banco) ---
W_TEMP          EQU 0x70
STATUS_TEMP     EQU 0x71
DIGIT_SEL       EQU 0x72
VAL_DSPL_1      EQU 0x73
VAL_DSPL_2      EQU 0x74
VAL_DSPL_3      EQU 0x75
VAL_DSPL_4      EQU 0x76

;--- Memoria General (Banco 0) ---
    CBLOCK 0x20
        DELAY_ACQ_Init
        DELAY1_Init
        DELAY2_Init
        DELAY1
        DELAY2
        SWEEP_LOOP      
        CONT_LDR        
        ESTADO_FSM      
        ADC_L           
        ADC_H           
        TEMP_X_L        
        TEMP_X_H
        TEMP_Y_L        
        TEMP_Y_H
        BCD_CEN         
        BCD_DEC         
        BCD_UNI         
        LDR_L           ; Byte bajo ADC exclusivo para LDR
        LDR_H           ; Byte alto ADC exclusivo para LDR
    ENDC

;===============================================================================
; DECLARACIÓN DE MACROS PARA CONFIGURACIÓN DE REGISTROS
;===============================================================================

;*******************************************************************************
; @brief Inicialización de Variables de Retardo
; @details Carga los valores base para los bucles de demora por software.
;*******************************************************************************
CFG_DELAYS MACRO
    MOVLW   d'10'       
    MOVWF   DELAY_ACQ_Init
    MOVLW   d'255'      
    MOVWF   DELAY1_Init
    MOVLW   d'26'       
    MOVWF   DELAY2_Init
    ENDM

;*******************************************************************************
; @brief Configuración de Puertos y Entradas/Salidas
; @details Configura TRIS, limpia los puertos y activa Pull-Ups internos en B.
;*******************************************************************************
CFG_PORTS MACRO
    BANKSEL ANSEL
    MOVLW   0x03        
    MOVWF   ANSEL
    CLRF    ANSELH
    BANKSEL TRISA
    MOVLW   b'00000011' 
    MOVWF   TRISA
    BANKSEL TRISB
    MOVLW   b'00000111' 
    MOVWF   TRISB
    BANKSEL TRISC
    MOVLW   b'11000000' 
    MOVWF   TRISC
    BANKSEL TRISD
    CLRF    TRISD       
    BANKSEL TRISE
    CLRF    TRISE       
    BANKSEL OPTION_REG
    MOVLW   b'00000011' 
    MOVWF   OPTION_REG
    BANKSEL WPUB
    MOVLW   b'00000111' 
    MOVWF   WPUB
    BANKSEL PORTA
    CLRF    PORTA
    CLRF    PORTB
    CLRF    PORTC
    CLRF    PORTD
    BANKSEL PORTE
    CLRF    PORTE
    ENDM

;*******************************************************************************
; @brief Configuración del Conversor Analógico a Digital
; @details Ajusta justificación a derecha para 10-bits.
;*******************************************************************************
CFG_ADC MACRO
    BANKSEL ADCON1
    MOVLW   0x80        
    MOVWF   ADCON1
    ENDM

;*******************************************************************************
; @brief Configuración de Interrupciones Generales y TMR0
; @details Limpia el Timer0 y habilita interrupciones globales.
;*******************************************************************************
CFG_ISR MACRO
    CLRF    TMR0
    BSF     INTCON, T0IE
    BSF     INTCON, GIE
    ENDM

;===============================================================================
; INICIALIZACIÓN DEL MCU (CÓDIGO ABSOLUTO)
;===============================================================================
    ORG 0x00            ; Vector de Reset
    GOTO INICIO         ; Salto al inicio del programa principal

    ORG 0x04            ; Vector de Interrupción
    GOTO ISR_INICIO     ; Salto a la Rutina de Servicio de Interrupción

    ORG 0x05            ; Ubicación Programa Principal en la memoria de programa

;===============================================================================
; INICIALIZACIÓN DE MACROS PARA CONFIGURACIÓN DE REGISTROS
;===============================================================================
INICIO
    ;-----Inicialización de Macros-------
    CFG_DELAYS
    CFG_PORTS
    CFG_ADC
    CFG_ISR
    
    CLRF    DIGIT_SEL
    CLRF    CONT_LDR
    CLRF    ESTADO_FSM  

;===============================================================================
; INICIO PROGRAMA PRINCIPAL
;===============================================================================
LOOP_PRINCIPAL
    BANKSEL ADCON0
    MOVLW   0x41        
    MOVWF   ADCON0
    CALL    DELAY_ACQ   
    BSF     ADCON0, GO  
    BTFSC   ADCON0, GO
    GOTO    $-1
    BANKSEL ADRESH
    MOVFW   ADRESH
    BANKSEL ADC_H
    MOVWF   ADC_H
    BANKSEL ADRESL
    MOVFW   ADRESL
    BANKSEL ADC_L
    MOVWF   ADC_L

    MOVFW   ESTADO_FSM
    XORLW   d'0'
    BTFSC   STATUS, Z
    GOTO    CALC_CELSIUS
    MOVFW   ESTADO_FSM
    XORLW   d'1'
    BTFSC   STATUS, Z
    GOTO    CALC_FAHRENHEIT
    GOTO    CALC_LUX

;-------------------------------------------------------------------------------
CALC_CELSIUS
    MOVFW   ADC_L
    MOVWF   TEMP_X_L
    MOVFW   ADC_H
    MOVWF   TEMP_X_H
    BCF     STATUS, C
    RLF     TEMP_X_L, F
    RLF     TEMP_X_H, F
    BCF     STATUS, C
    RLF     TEMP_X_L, F
    RLF     TEMP_X_H, F
    MOVFW   ADC_L
    MOVWF   TEMP_Y_L
    MOVFW   ADC_H
    MOVWF   TEMP_Y_H
    BCF     STATUS, C
    RRF     TEMP_Y_H, F
    RRF     TEMP_Y_L, F
    MOVFW   TEMP_Y_L
    ADDWF   TEMP_X_L, F
    BTFSC   STATUS, C
    INCF    TEMP_X_H, F
    MOVFW   TEMP_Y_H
    ADDWF   TEMP_X_H, F
    
    CALL    BIN_TO_BCD
    MOVLW   0x39        
    MOVWF   VAL_DSPL_4
    GOTO    EVAL_ALARMAS

;-------------------------------------------------------------------------------
CALC_FAHRENHEIT
    MOVFW   ADC_L
    MOVWF   TEMP_X_L
    MOVFW   ADC_H
    MOVWF   TEMP_X_H
    BCF     STATUS, C
    RLF     TEMP_X_L, F
    RLF     TEMP_X_H, F
    BCF     STATUS, C
    RLF     TEMP_X_L, F
    RLF     TEMP_X_H, F
    BCF     STATUS, C
    RLF     TEMP_X_L, F
    RLF     TEMP_X_H, F
    MOVFW   ADC_L
    MOVWF   TEMP_Y_L
    MOVFW   ADC_H
    MOVWF   TEMP_Y_H
    BCF     STATUS, C
    RRF     TEMP_Y_H, F
    RRF     TEMP_Y_L, F
    BCF     STATUS, C
    RRF     TEMP_Y_H, F
    RRF     TEMP_Y_L, F
    MOVFW   TEMP_Y_L
    ADDWF   TEMP_X_L, F
    BTFSC   STATUS, C
    INCF    TEMP_X_H, F
    MOVFW   TEMP_Y_H
    ADDWF   TEMP_X_H, F
    MOVLW   0x40        
    ADDWF   TEMP_X_L, F
    BTFSC   STATUS, C
    INCF    TEMP_X_H, F
    MOVLW   0x01
    ADDWF   TEMP_X_H, F
    
    CALL    BIN_TO_BCD
    MOVLW   0x71        
    MOVWF   VAL_DSPL_4
    GOTO    EVAL_ALARMAS

;-------------------------------------------------------------------------------
CALC_LUX
    BANKSEL ADCON0
    MOVLW   0x45        
    MOVWF   ADCON0
    CALL    DELAY_ACQ
    BSF     ADCON0, GO
    BTFSC   ADCON0, GO
    GOTO    $-1
    BANKSEL ADRESH
    MOVFW   ADRESH
    BANKSEL LDR_H       ; Guardamos en variable exclusiva
    MOVWF   LDR_H
    BANKSEL ADRESL
    MOVFW   ADRESL
    BANKSEL LDR_L       ; Guardamos en variable exclusiva
    MOVWF   LDR_L
    
    ; --- CURVA DE CARACTERIZACIÓN (Aproximación por Tramos) ---
    MOVFW   LDR_H
    SUBLW   0x02        
    BTFSS   STATUS, C
    GOTO    LUX_999

    MOVFW   LDR_H
    XORLW   0x02        
    BTFSC   STATUS, Z
    GOTO    LUX_350

    MOVFW   LDR_H
    XORLW   0x01        
    BTFSC   STATUS, Z
    GOTO    LUX_080

    MOVFW   LDR_L
    SUBLW   d'60'       
    BTFSS   STATUS, C
    GOTO    LUX_015     
    GOTO    LUX_000     

; --- CARGA DE VALORES BCD SEGÚN EL TRAMO ---
LUX_999
    MOVLW   0x09
    MOVWF   BCD_CEN
    MOVLW   0x09
    MOVWF   BCD_DEC
    MOVLW   0x09
    MOVWF   BCD_UNI
    GOTO    LOAD_LUX_DSPL

LUX_350
    MOVLW   0x03
    MOVWF   BCD_CEN
    MOVLW   0x05
    MOVWF   BCD_DEC
    MOVLW   0x00
    MOVWF   BCD_UNI
    GOTO    LOAD_LUX_DSPL

LUX_080
    MOVLW   0x00
    MOVWF   BCD_CEN
    MOVLW   0x08
    MOVWF   BCD_DEC
    MOVLW   0x00
    MOVWF   BCD_UNI
    GOTO    LOAD_LUX_DSPL

LUX_015
    MOVLW   0x00
    MOVWF   BCD_CEN
    MOVLW   0x01
    MOVWF   BCD_DEC
    MOVLW   0x05
    MOVWF   BCD_UNI
    GOTO    LOAD_LUX_DSPL

LUX_000
    CLRF    BCD_CEN
    CLRF    BCD_DEC
    CLRF    BCD_UNI

LOAD_LUX_DSPL
    MOVFW   BCD_CEN
    CALL    READ_TABLE
    MOVWF   VAL_DSPL_1
    MOVFW   BCD_DEC
    CALL    READ_TABLE
    IORLW   0x80        
    MOVWF   VAL_DSPL_2
    MOVFW   BCD_UNI
    CALL    READ_TABLE
    MOVWF   VAL_DSPL_3
    MOVLW   0x73        
    MOVWF   VAL_DSPL_4

;-------------------------------------------------------------------------------
EVAL_ALARMAS
    BANKSEL ADC_L
    MOVFW   ADC_H
    SUBLW   0x00        
    BTFSS   STATUS, C
    GOTO    TEMP_NORMAL 
    MOVFW   ADC_L
    SUBLW   0x41        
    BTFSS   STATUS, C
    GOTO    TEMP_NORMAL 

TEMP_BAJA
    BANKSEL PORTE
    BSF     OPTO_CALEF  
    BANKSEL PORTA
    BCF     LED_VERDE   
    BSF     LED_ROJO    
    GOTO    EVAL_PUERTA

TEMP_NORMAL
    BANKSEL PORTE
    BCF     OPTO_CALEF  
    BANKSEL PORTA
    BSF     LED_VERDE   
    BCF     LED_ROJO    

EVAL_PUERTA
    BANKSEL ADCON0
    MOVLW   0x45
    MOVWF   ADCON0
    CALL    DELAY_ACQ
    BSF     ADCON0, GO
    BTFSC   ADCON0, GO
    GOTO    $-1
    BANKSEL ADRESH
    MOVFW   ADRESH
    BANKSEL LDR_H       ; Guardamos en variable exclusiva
    MOVWF   LDR_H
    BANKSEL ADRESL
    MOVFW   ADRESL
    BANKSEL LDR_L       ; Guardamos en variable exclusiva
    MOVWF   LDR_L

    BANKSEL LDR_H
    MOVFW   LDR_H
    SUBLW   0x01
    BTFSS   STATUS, C
    GOTO    PUERTA_ABIERTA     
    MOVFW   LDR_H
    XORLW   0x01
    BTFSS   STATUS, Z
    GOTO    PUERTA_CERRADA   
    MOVFW   LDR_L
    SUBLW   0x99
    BTFSS   STATUS, C
    GOTO    PUERTA_ABIERTA     
    GOTO    PUERTA_CERRADA

PUERTA_ABIERTA
    MOVFW   CONT_LDR
    SUBLW   d'20'       
    BTFSC   STATUS, C
    INCF    CONT_LDR, F
    
    BANKSEL PORTA
    BCF     LED_VERDE   
    
    BTFSS   CONT_LDR, 0 
    GOTO    ROJO_OFF
    BSF     LED_ROJO    
    GOTO    SWEEP_DELAY
ROJO_OFF
    BCF     LED_ROJO    
    GOTO    SWEEP_DELAY

PUERTA_CERRADA
    CLRF    CONT_LDR
    BANKSEL PORTA
    BCF     BUZZER      
    GOTO    SWEEP_DELAY

;-------------------------------------------------------------------------------
SWEEP_DELAY
    MOVLW   d'50'
    MOVWF   SWEEP_LOOP
POLL_BOTONES
    MOVFW   CONT_LDR
    SUBLW   d'6'
    BTFSC   STATUS, C
    GOTO    LEER_BOTONES 
    
    MOVLW   d'25'
    SUBWF   SWEEP_LOOP, W
    BANKSEL PORTA
    BTFSC   STATUS, C
    BSF     BUZZER      
    BTFSS   STATUS, C
    BCF     BUZZER      

LEER_BOTONES
    BANKSEL PORTB
    BTFSS   BTN_CELSIUS    
    GOTO    SET_ESTADO_0 
    BTFSS   BTN_FAHRENHEIT
    GOTO    SET_ESTADO_1
    BTFSS   BTN_LUX
    GOTO    SET_ESTADO_2
    GOTO    FIN_POLL

SET_ESTADO_0
    BANKSEL ESTADO_FSM
    CLRF    ESTADO_FSM
    GOTO    FIN_POLL
SET_ESTADO_1
    BANKSEL ESTADO_FSM
    MOVLW   0x01
    MOVWF   ESTADO_FSM
    GOTO    FIN_POLL
SET_ESTADO_2
    BANKSEL ESTADO_FSM
    MOVLW   0x02
    MOVWF   ESTADO_FSM

FIN_POLL
    CALL    DELAY_20ms
    DECFSZ  SWEEP_LOOP, F
    GOTO    POLL_BOTONES
    GOTO    LOOP_PRINCIPAL

;===============================================================================
; INICIALIZACIÓN DE RUTINAS DE SERVICIO DE INTERRUPCIÓN
;===============================================================================
ISR_INICIO
    ;--------Guardado de Contexto--------
    MOVWF   W_TEMP
    SWAPF   STATUS, W
    MOVWF   STATUS_TEMP
    
    ;------------------------------------
    ;---Identificación de Interrupción---
    ;------------------------------------
    BCF     STATUS, RP0
    BCF     STATUS, RP1

    BTFSC   INTCON, T0IF
    GOTO    ISR_TMR0
    GOTO    ISR_FIN

;*******************************************************************************
; @brief Inicio de ISR para interrupciones por TMR0
;
; @details Realiza el multiplexado dinámico de los 4 displays 7-segmentos.
;*******************************************************************************
ISR_TMR0
    BCF     INTCON, T0IF
    CLRF    PORTC       
    CLRF    PORTD
    NOP

    MOVFW   DIGIT_SEL
    XORLW   0x00
    BTFSC   STATUS, Z
    GOTO    SHOW_D1
    MOVFW   DIGIT_SEL
    XORLW   0x01
    BTFSC   STATUS, Z
    GOTO    SHOW_D2
    MOVFW   DIGIT_SEL
    XORLW   0x02
    BTFSC   STATUS, Z
    GOTO    SHOW_D3
    GOTO    SHOW_D4

SHOW_D1
    MOVFW   VAL_DSPL_1
    MOVWF   PORTD
    MOVLW   b'00000001'
    MOVWF   PORTC
    INCF    DIGIT_SEL, F
    GOTO    ISR_FIN
SHOW_D2
    MOVFW   VAL_DSPL_2
    MOVWF   PORTD
    MOVLW   b'00000010'
    MOVWF   PORTC
    INCF    DIGIT_SEL, F
    GOTO    ISR_FIN
SHOW_D3
    MOVFW   VAL_DSPL_3
    MOVWF   PORTD
    MOVLW   b'00000100'
    MOVWF   PORTC
    INCF    DIGIT_SEL, F
    GOTO    ISR_FIN
SHOW_D4
    MOVFW   VAL_DSPL_4
    MOVWF   PORTD
    MOVLW   b'00001000'
    MOVWF   PORTC
    CLRF    DIGIT_SEL

;===============================================================================
; FINALIZACIÓN DE RUTINAS DE SERVICIO DE INTERRUPCIÓN
;===============================================================================
ISR_FIN
    ;-Bajada de Banderas de Interrupción-
    ; (T0IF se bajó dentro de la subrutina ISR_TMR0)
    
    ;------------------------------------
    ;------Restauración de Contexto------
    ;------------------------------------
    SWAPF   STATUS_TEMP, W
    MOVWF   STATUS
    SWAPF   W_TEMP, F
    SWAPF   W_TEMP, W
    RETFIE

;===============================================================================
; SUBRUTINAS
;===============================================================================

;*******************************************************************************
; @brief Lectura protegida de Tabla 7-Segmentos
;
; @details Manejo avanzado de PCLATH para evitar el colapso por "Page Boundary".
;*******************************************************************************
READ_TABLE
    MOVWF   TEMP_Y_L        
    MOVLW   HIGH TABLE_DECO 
    MOVWF   PCLATH          
    MOVLW   LOW TABLE_DECO  
    ADDWF   TEMP_Y_L, W     
    BTFSC   STATUS, C       
    INCF    PCLATH, F       
    MOVWF   PCL             

TABLE_DECO
    RETLW   0x3F ; 0
    RETLW   0x06 ; 1
    RETLW   0x5B ; 2
    RETLW   0x4F ; 3
    RETLW   0x66 ; 4
    RETLW   0x6D ; 5
    RETLW   0x7D ; 6
    RETLW   0x07 ; 7
    RETLW   0x7F ; 8
    RETLW   0x67 ; 9

;*******************************************************************************
; @brief Conversión Hexadecimal a BCD
;
; @details Transformación de 16-bits crudos a formato BCD para Displays.
;*******************************************************************************
BIN_TO_BCD
    CLRF    BCD_CEN
    CLRF    BCD_DEC
    CLRF    BCD_UNI
REST_1000  
    MOVLW   0xE8
    SUBWF   TEMP_X_L, F
    MOVLW   0x03
    BTFSS   STATUS, C
    ADDLW   1
    SUBWF   TEMP_X_H, F
    BTFSC   STATUS, C
    GOTO    REST_1000
    MOVLW   0xE8
    ADDWF   TEMP_X_L, F
    MOVLW   0x03
    BTFSC   STATUS, C
    ADDLW   1
    ADDWF   TEMP_X_H, F
REST_100   
    MOVLW   0x64
    SUBWF   TEMP_X_L, F
    MOVLW   0x00
    BTFSS   STATUS, C
    ADDLW   1
    SUBWF   TEMP_X_H, F
    BTFSS   STATUS, C
    GOTO    FIN_100
    INCF    BCD_CEN, F
    GOTO    REST_100
FIN_100
    MOVLW   0x64
    ADDWF   TEMP_X_L, F
    BTFSC   STATUS, C
    INCF    TEMP_X_H, F
REST_10    
    MOVLW   0x0A
    SUBWF   TEMP_X_L, F
    MOVLW   0x00
    BTFSS   STATUS, C
    ADDLW   1
    SUBWF   TEMP_X_H, F
    BTFSS   STATUS, C
    GOTO    FIN_10
    INCF    BCD_DEC, F
    GOTO    REST_10
FIN_10
    MOVLW   0x0A
    ADDWF   TEMP_X_L, F
    MOVFW   TEMP_X_L
    MOVWF   BCD_UNI

    MOVFW   BCD_CEN
    CALL    READ_TABLE
    MOVWF   VAL_DSPL_1
    MOVFW   BCD_DEC
    CALL    READ_TABLE
    IORLW   0x80        
    MOVWF   VAL_DSPL_2
    MOVFW   BCD_UNI
    CALL    READ_TABLE
    MOVWF   VAL_DSPL_3
    RETURN

;*******************************************************************************
; @brief Retardo de Adquisición ADC
;
; @details Tiempo de carga del capacitor de Sample & Hold.
;*******************************************************************************
DELAY_ACQ
    MOVFW   DELAY_ACQ_Init
    MOVWF   DELAY1
L_ACQ
    DECFSZ  DELAY1, F
    GOTO    L_ACQ
    RETURN

;*******************************************************************************
; @brief Retardo Bloqueante de 20ms
;
; @details Utilizado como paso base para el escaneo de botones (Polling).
;*******************************************************************************
DELAY_20ms
    MOVFW   DELAY2_Init
    MOVWF   DELAY2
L_20_1
    MOVFW   DELAY1_Init
    MOVWF   DELAY1
L_20_2
    DECFSZ  DELAY1, F
    GOTO    L_20_2
    DECFSZ  DELAY2, F
    GOTO    L_20_1
    RETURN

;===============================================================================
; FIN PROGRAMA PRINCIPAL
;===============================================================================
    END


