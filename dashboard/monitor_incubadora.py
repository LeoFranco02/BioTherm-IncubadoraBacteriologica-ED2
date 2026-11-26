import serial
import time
import csv
import matplotlib.pyplot as plt
import matplotlib.animation as animation

# --- CONFIGURACIÓN ---
# Cambiá 'COM3' por el puerto que te asigne Windows al conectar el CP2102
PUERTO = 'COM3' 
BAUDIOS = 9600

# Variables para almacenar los datos en tiempo real
tiempos = []
temperaturas = []
luxes = []
tiempo_inicio = time.time()

# --- PREPARACIÓN DEL ARCHIVO CSV ---
nombre_archivo = "registro_incubadora.csv"
with open(nombre_archivo, mode='w', newline='') as file:
    writer = csv.writer(file)
    writer.writerow(["Tiempo (s)", "Temperatura (C)", "Iluminacion (Lux)"]) # Cabeceras

# --- CONEXIÓN SERIE ---
try:
    puerto_serie = serial.Serial(PUERTO, BAUDIOS, timeout=1)
    print(f"Conectado exitosamente al puerto {PUERTO}")
except Exception as e:
    print(f"Error al conectar: {e}. Verificá el cable y el número de puerto COM.")
    exit()

# --- CONFIGURACIÓN DEL GRÁFICO (MATPLOTLIB) ---
fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(8, 6))
fig.canvas.manager.set_window_title('Monitor de Incubadora')

def actualizar_grafico(i):
    try:
        # Leer la línea que manda el PIC y decodificarla
        if puerto_serie.in_waiting > 0:
            linea = puerto_serie.readline().decode('utf-8').strip()
            
            # El PIC debe mandar: "Temp,Lux" (ej: "37,350")
            datos = linea.split(',')
            
            if len(datos) == 2:
                temp = float(datos[0])
                lux = float(datos[1])
                tiempo_actual = round(time.time() - tiempo_inicio, 1)
                
                # Guardar en listas
                tiempos.append(tiempo_actual)
                temperaturas.append(temp)
                luxes.append(lux)
                
                # Mantener solo los últimos 50 datos en pantalla para que no colapse
                tiempos_plot = tiempos[-50:]
                temp_plot = temperaturas[-50:]
                lux_plot = luxes[-50:]
                
                # Guardar en el CSV al instante
                with open(nombre_archivo, mode='a', newline='') as file:
                    writer = csv.writer(file)
                    writer.writerow([tiempo_actual, temp, lux])
                
                # Refrescar gráfico de Temperatura
                ax1.clear()
                ax1.plot(tiempos_plot, temp_plot, 'r-', label='Temperatura (°C)')
                ax1.set_ylabel('°C')
                ax1.legend(loc='upper left')
                ax1.grid(True)
                
                # Refrescar gráfico de Lux
                ax2.clear()
                ax2.plot(tiempos_plot, lux_plot, 'b-', label='Iluminación (Lux)')
                ax2.set_xlabel('Tiempo (s)')
                ax2.set_ylabel('Lux')
                ax2.legend(loc='upper left')
                ax2.grid(True)
                
    except Exception as e:
        print(f"Error de lectura: {e}")

# --- BUCLE DE ANIMACIÓN ---
# Ejecuta la función 'actualizar_grafico' cada 1000 milisegundos (1 segundo)
ani = animation.FuncAnimation(fig, actualizar_grafico, interval=1000, cache_frame_data=False)

plt.tight_layout()
plt.show()

# Cerrar el puerto de forma segura al cerrar la ventana del gráfico
puerto_serie.close()
print("Transmisión finalizada y guardada en CSV.")
