# Guía de Contribución — BioTherm

Gracias por interesarte en BioTherm, un proyecto educativo de Electrónica Digital II (UNC) basado en el microcontrolador PIC16F887 en lenguaje ensamblador.

## ¿Cómo contribuir?

1. **Fork** este repositorio.
2. Crea una rama desde `main`: `git checkout -b feature/nombre-de-tu-mejora`
3. Realiza tus cambios y commitea con mensajes claros.
4. Abre un Pull Request describiendo qué cambiaste y por qué.

## Áreas donde se aceptan contribuciones

- Mejoras al firmware en assembler (optimización de ciclos, corrección de bugs).
- Nuevas funcionalidades para el dashboard de Python (exportación, alertas, etc.).
- Documentación adicional (esquemáticos, fotos del hardware, tutoriales de montaje).
- Traducciones del README.

## Normas

- No subir binarios compilados (`.hex`, `.cof`, etc.).
- Mantener el código en español (idioma del proyecto original).
- Probar en hardware real antes de proponer cambios críticos al control térmico.

## Reporte de problemas

Si encontrás un error en el firmware o en el dashboard, abrí un issue describiendo:
- Qué esperabas que ocurriera.
- Qué ocurrió realmente.
- Pasos para reproducirlo.
- Hardware usado (PIC16F887, programador, versión de MPLAB, etc.).