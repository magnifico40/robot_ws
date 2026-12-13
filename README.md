# Wstęp

Repozytorium zawiera oprogramowanie prototypu autonomicznego robota mobilnego przeznaczonego do mapowania 2D oraz bezkontaktowej inspekcji infrastruktury przemysłowej, zrealizowanego w ramach pracy dyplomowej inżynierskiej. System łączy architekturę niskopoziomową, opartą o mikrokontrolery ESP32-S3 z warstwą wysokopoziomową w środowisku ROS 2 Jazzy. Platforma wykrywa przegrzania, zmiany jakości powietrza oraz obecność osób w strefie roboczej, udostępniając podgląd i sterowanie misją w dedykowanej aplikacji operatorskiej.

# Struktura

1. /ESP32_Code
   * esp32_s3_foc.ino - kod sterowników silnika
   * esp_MASTER.ino - kod mastera ESP32, pośrednik między sterownikami silnika a komputerem pokładowym (Radxa), odczyt czujników (IMU, kamera termowizyjna, czujnik środowiskowy)

2. /HMI
   * app.py - kod pulpitu operatorskiego
   * requirements.txt - zależności Pythona potrzebne do uruchomienia pulpitu operatorskiego (PyQt5, OpenCV, websocket-client, requests, PyYAML)

3. /src/my_robot_system
   * /config
     * camera_extrinsic_calibration.yaml - macierz transformacji lidar -> kamera 
     * camera_intrinsic_calibration.yaml - parametry wewnętrzne kamery: macierz kamery i dystorsja 
     * ekf.yaml - konfiguracja filtru EKF (fuzja odometrii kół i IMU)
     * general_configuration.yaml - ustawienia ogólne: topiki lidaru i kamery, rozmiar obrazu, parametry szachownicy kalibracyjnej, ścieżki
     * nav2_params.yaml - parametry nawigacji Nav2 (planery, mapy kosztów, limity prędkości)
   * /launch
     * robot_launch.py - statyczne transformacje TF i EKF
     * localization_launch_mod.py - lokalizacja na zapisanej mapie (SLAM Toolbox)
     * nav2_custom_launch.py - uruchomienie węzłów Nav2
   * /my_robot_system
     * serial_node.py - most ROS - ESP32 master: odbiór danych z czujników, wysyłanie prędkości kół
     * recognition_node.py - obsługa kamery, wykrywanie osób (YOLOv8), rzutowanie lidaru na obraz
     * thermo_rgb_fusion_node.py - nakładanie obrazu termowizyjnego na RGB, wykrywanie przegrzanych punktów
     * ros_api.py - most dla HMI, uruchamianie SLAM / lokalizacji / Nav2
     * pose_map.py - publikuje pozycję robota na mapie (X, Y, orientacja)
     * save_map_all.py - zapis mapy do plików .pgm i .yaml
     * get_intrinsic_camera_calibration.py - narzędzie do kalibracji kamery
     
4. start.sh - skrypt odpalający system robota 

# Instalacja i konfiguracja środowiska

## 1. Wymagania

- Komputer pokładowy z systemem Linux Ubuntu zgodny z wydaniem ROS 2 Jazzy Jalisco 
- Komputer operatora (HMI): dowolny system z Pythonem 3, w tej samej sieci co robot.
- ESP32-S3 jako pośrednik miedzy sterownikami silników, a komputerem pokładowym

## 2. Pobranie projektu

### Opcja A: klonowanie z repozytorium na komputerze pokładowym robota

```bash
git clone https://github.com/magnifico40/robot_ws.git
```


### Opcja B: archiwum ZIP

1. Wejdź na stronę repozytorium: https://github.com/magnifico40/robot_ws
2. Kliknij **Code -> Download ZIP**.
3. Rozpakuj archiwum na komputerze pokładowym robota


## 3. Instalacja ROS 2
Pobierz wydanie ROS2 Jazzy Jalisco zgodnie z instrukcją:
https://docs.ros.org/en/jazzy/Installation.html



## 4. Pakiety ROS 2
Pobierz wymagane pakiety ROS2
Wszystkie poniższe pakiety są dostępne jako gotowe paczki `apt` dla wydań z listy powyżej. Wzorzec polecenia jest zawsze taki sam:

```bash
sudo apt update
sudo apt install ros-jazzy-<nazwa-pakietu>
```




| Do czego w projekcie | Pakiet (`apt`) | Dokumentacja i instrukcja |
|---|---|---|
| Nawigacja autonomiczna (Nav2) | `navigation2`, `nav2-bringup` | https://docs.nav2.org/ -> *Getting Started* |
| Mapowanie i lokalizacja (SLAM Toolbox) | `slam-toolbox` | https://github.com/SteveMacenski/slam_toolbox |
| Filtr EKF (fuzja odometrii kół i IMU) | `robot-localization` | https://github.com/cra-ros-pkg/robot_localization |
| Obsługa LiDAR| `rplidar-ros`| https://github.com/Slamtec/rplidar_ros |

## 5. Budowa pakietu




Po instalacji ROS 2 oraz wymaganych pakietów przebuduj środowisko:
```bash
source /opt/ros/jazzy/setup.bash 
cd robot_ws
colcon build
```
Przejdź do folderu, gdzie jest skrypt startowy start.sh i uruchom system:
```bash
bash start.sh
```


## 6. Pulpit operatora (HMI) na komputerze
Skopiuj folder HMI na komputer operatora, następnie przygotuj środowisko:
```bash
cd HMI
pip install -r requirements.txt
```

## 7. Firmware ESP32

1. Zainstaluj Arduino IDE: https://www.arduino.cc/en/software
2. Dodaj obsługę płytek ESP32: https://docs.espressif.com/projects/arduino-esp32/en/latest/installing.html
3. Zainstaluj biblioteki z menedżera bibliotek (*Sketch -> Include Library -> Manage Libraries*):

| Plik | Biblioteki |
|---|---|
| `esp_MASTER.ino` | `Adafruit BNO08x`, `Adafruit MLX90640`, `Adafruit BME680 Library`, `Adafruit Unified Sensor`

4. Wybierz właściwą płytkę, wgraj `esp_MASTER.ino` 

# Obsługa robota

Praca z robotem składa się z dziewięciu kroków: od włączenia zasilania, przez przygotowanie mapy i wyznaczenie trasy, po autonomiczną inspekcję. Kroki 5 i 6 (mapowanie) wykonuje się tylko przy pierwszym uruchomieniu w nowym otoczeniu albo gdy mapa wymaga aktualizacji.


## 1. Uruchomienie robota

Włącz główne zasilanie. Uruchamia się wtedy komputer pokładowy (Radxa), mikrokontroler master oraz sterowniki silników.

Na komputerze pokładowym muszą pracować węzły ROS 2. Można skonfigurować skypt uruchamiający start.sh, by odpalał sią automatycznie, po załączeniu zasilania robota.

## 2. Kalibracja silników

Po włączeniu zasilania sterowniki silników automatycznie wykonują procedurę kalibracji. Podczas kalibracji silniki się obracają, więc zadbaj o wolną przestrzeń wokół robota. Poczekaj do jej zakończenia, zanim zaczniesz sterować robotem.

## 3. Uruchomienie pulpitu operatora

Na komputerze w **tej samej sieci lokalnej** co robot uruchom aplikację HMI:

```bash
cd HMI
python3 app.py
```

## 4. Połączenie z robotem

W polu **IP Robota** wpisz adres IP robota i kliknij **Połącz**. Aplikacja nawiązuje połączenie WebSocket (telemetria i sterowanie) oraz pobiera podgląd wideo z kamery. Po połączeniu pojawiają się dane z czujników (bateria, temperatura, wilgotność, jakość powietrza).

Od tej chwili możesz jeździć robotem ręcznie klawiszami **W A S D**. Przycisk **STOP AWARYJNY** zatrzymuje robota i blokuje wysyłanie celów nawigacji, dopóki nie odblokujesz robota.

## 5. Mapowanie przestrzeni (tylko przy pierwszym uruchomieniu)

1. W sekcji **Tryb nawigacji** kliknij **Uruchom SLAM**. Robot zaczyna budować mapę (SLAM Toolbox).
2. Steruj robotem ręcznie (**W A S D**) i przejedź całe otoczenie. Mapa rysuje się na bieżąco.
3. Kliknij **Zapisz i pobierz mapę** i podaj nazwę. Robot zapisuje mapę (pliki `.pgm` i `.yaml`) w katalogu `maps/` workspace, a aplikacja pobiera ją na komputer do folderu `Mapy_Robot/`.
4. Kliknij **Zatrzymaj SLAM**.

Podczas mapowania wykrywanie anomalii jest wyłączone.

## 6. Wczytanie mapy na pulpit

Kliknij **Wczytaj mapę** i wskaż plik `.yaml` mapy (po zapisaniu nowej mapy aplikacja wczytuje ją sama).

> Lokalizacja używa mapy zapisanej **na robocie**, pod nazwą taką jak wybrana mapa. Jeśli wczytujesz mapę z komputera, upewnij się, że plik o tej samej nazwie jest w katalogu `maps/` na robocie.

## 7. Lokalizacja robota na mapie

Kliknij **Uruchom lokalizację** (wymaga wczytanej mapy). Robot uruchamia SLAM Toolbox w trybie lokalizacji oraz Nav2, a następnie ustala swoją pozycję na mapie. Gdy lokalizacja zadziała, na mapie pojawia się pozycja robota.

W tym momencie włącza się **tryb inspekcji**: robot zaczyna wykrywać osoby (kamera RGB + lidar) i przegrzane punkty (kamera termowizyjna). Status operacji pokazuje etykieta w sekcji **Tryb nawigacji**.

## 8. Wyznaczenie trasy inspekcji

Trasę zaznacza się bezpośrednio na mapie:

| Akcja | Efekt |
|---|---|
| **Prawy przycisk myszy** | Dodaje kolejny punkt trasy (nic nie jest jeszcze wysyłane). |
| **Lewy przycisk myszy** po dodaniu punktów | Dodaje punkt końcowy i przesyła całą trasę do zatwierdzenia. |
| **Lewy przycisk myszy** bez punktów trasy | Wysyła pojedynczy cel nawigacji. |

Przycisk **Wyczyść ścieżkę** usuwa zaplanowane punkty i ślad robota.

## 9. Rozpoczęcie autonomicznej inspekcji

Po kliknięciu punktu końcowego aplikacja wyświetla okno z liczbą punktów i współrzędnymi celu. Po potwierdzeniu (**Tak**) trasa trafia do robota, który jedzie po kolejnych punktach autonomicznie (Nav2, omijanie przeszkód na podstawie lidaru). W trakcie jazdy możesz w każdej chwili zatrzymać robota przyciskiem **STOP AWARYJNY**.

### Wyniki inspekcji

Wykryte anomalie (przegrzane punkty i osoby) są zaznaczane na mapie i dodawane do **Listy anomalii**. Kliknięcie znacznika na mapie lub pozycji listy otwiera okno oceny, w którym można:

- **Akceptuj** lub **Odrzuć** wykrycie,
- **Otwórz plik**, aby zobaczyć zdjęcie.

Zdjęcia zapisują się lokalnie w folderze `Inspekcje_Zdjecia/`. Warstwę danych na mapie (zanieczyszczenie powietrza, temperatura, wilgotność lub brak) wybierasz listą **Warstwa**.

### Zakończenie pracy

Kliknij **Zatrzymaj lokalizację**, aby zakończyć inspekcję i wyłączyć lokalizację oraz Nav2. Następnie wyłącz główne zasilanie robota.
