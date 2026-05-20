#!/usr/bin/env python3
import RPi.GPIO as GPIO
import time
from hx711 import HX711

# =========================
# FIREBASE IMPORTS
# =========================
import firebase_admin
from firebase_admin import credentials, firestore, messaging

# =========================
# SETUP
# =========================
GPIO.setmode(GPIO.BCM)
GPIO.setwarnings(False)

# =========================
# FIREBASE INIT
# =========================
cred = credentials.Certificate("smartbin-key.json")
firebase_admin.initialize_app(cred)

db = firestore.client()

# =========================
# PINS
# =========================
LEFT_SENSOR = 4
RIGHT_SENSOR = 23

ENA, IN1, IN2 = 12, 25, 11
ENB, IN3, IN4 = 13, 14, 15

# Ultrasonic sensors wiring
# TOP sensor (at top of bin) - physical pins: VCC=2, TRIG=5, ECHO=6, GND=??
# Using BCM numbering for top sensor: physical 5 -> BCM? (original used BCM5), physical 6 -> BCM? (original used BCM6)
# FRONT sensor (front of robot) - physical pins: VCC=2, TRIG=11, ECHO=12, GND=6
# Using BCM numbering: physical 11 -> BCM17, physical 12 -> BCM18
# We'll keep two separate pin pairs (BCM numbers):
TOP_TRIG = 5
TOP_ECHO = 6
FRONT_TRIG = 17
FRONT_ECHO = 18

HX_DOUT = 20
HX_SCK = 21

# Front ultrasonic obstacle threshold (cm)
OBSTACLE_THRESHOLD = 15
SPEED_CM_PER_SEC = 10

# =========================
# GPIO SETUP
# =========================
GPIO.setup(LEFT_SENSOR, GPIO.IN)
GPIO.setup(RIGHT_SENSOR, GPIO.IN)

for pin in [IN1, IN2, IN3, IN4, ENA, ENB]:
    GPIO.setup(pin, GPIO.OUT)

GPIO.setup(TOP_TRIG, GPIO.OUT)
GPIO.setup(TOP_ECHO, GPIO.IN)
GPIO.setup(FRONT_TRIG, GPIO.OUT)
GPIO.setup(FRONT_ECHO, GPIO.IN)

# =========================
# PWM
# =========================
pwmA = GPIO.PWM(ENA, 100)
pwmB = GPIO.PWM(ENB, 100)

pwmA.start(50)
pwmB.start(50)

# =========================
# HX711
# =========================
hx = HX711(HX_DOUT, HX_SCK)

# =========================
# MOTOR FUNCTIONS
# =========================
def stop():
    GPIO.output(IN1, 0)
    GPIO.output(IN2, 0)
    GPIO.output(IN3, 0)
    GPIO.output(IN4, 0)

def forward():
    ensure_no_obstacle()
    GPIO.output(IN1, 1)
    GPIO.output(IN2, 0)
    GPIO.output(IN3, 1)
    GPIO.output(IN4, 0)

def left():
    ensure_no_obstacle()
    GPIO.output(IN1, 0)
    GPIO.output(IN2, 1)
    GPIO.output(IN3, 1)
    GPIO.output(IN4, 0)

def right():
    ensure_no_obstacle()
    GPIO.output(IN1, 1)
    GPIO.output(IN2, 0)
    GPIO.output(IN3, 0)
    GPIO.output(IN4, 1)

# =========================
# SENSORS
# =========================
def read_weight():
    vals = hx.get_raw_data()
    raw = sum(vals) / len(vals)
    return abs(raw - BASELINE) / 400000

def read_distance(trig_pin=TOP_TRIG, echo_pin=TOP_ECHO):
    """Read distance (cm) from the specified ultrasonic sensor pins.
    Defaults to the TOP sensor when no pins are provided.
    Returns 999 on timeout.
    """
    GPIO.output(trig_pin, False)
    time.sleep(0.01)

    GPIO.output(trig_pin, True)
    time.sleep(0.00001)
    GPIO.output(trig_pin, False)

    start = time.time()
    timeout = start + 0.02

    while GPIO.input(echo_pin) == 0:
        start = time.time()
        if time.time() > timeout:
            return 999

    while GPIO.input(echo_pin) == 1:
        end = time.time()
        if time.time() > timeout:
            return 999

    return (end - start) * 17150


def is_obstacle_present():
    """Return True if an obstacle is detected within OBSTACLE_THRESHOLD cm."""
    try:
        dist = read_distance(trig_pin=FRONT_TRIG, echo_pin=FRONT_ECHO)
        if dist == 999:
            return False
        return dist <= OBSTACLE_THRESHOLD
    except Exception:
        return False


def ensure_no_obstacle():
    """If an obstacle is present, stop and wait until it's gone before returning."""
    if is_obstacle_present():
        global obstacle_notified, state
        print(f"Obstacle detected within {OBSTACLE_THRESHOLD} cm — stopping")
        stop()
        # update state and notify once
        state = "STOP_OBSTACLE"
        try:
            db.collection("smartbin").document("status").set({
                "status": state,
                "weight": read_weight(),
                "distance": read_distance()
            })
        except Exception:
            pass

        if not obstacle_notified:
            try:
                send_obstacle_notification()
            except Exception:
                pass
            obstacle_notified = True

        # wait until clear
        while is_obstacle_present():
            time.sleep(0.2)

        print("Obstacle cleared — resuming")
        obstacle_notified = False
        # resume moving
        state = "ACTIVE"
        try:
            db.collection("smartbin").document("status").set({
                "status": state,
                "weight": read_weight(),
                "distance": read_distance()
            })
        except Exception:
            pass

# =========================
# NOTIFICATION HELPERS
# =========================
def send_pickup_notification(location="SmartBin"):
    try:
        msg = messaging.Message(
            notification=messaging.Notification(
                title=f"{location} ready for pickup",
                body="The bin is ready for pickup."
            ),
            topic='smartbin_pickup'
        )
        resp = messaging.send(msg)
        print('Notification sent:', resp)
    except Exception as e:
        print('Failed to send notification:', e)


def send_obstacle_notification():
    try:
        msg = messaging.Message(
            notification=messaging.Notification(
                title=f"Robot stopped — obstacle detected",
                body="The robot stopped because an obstacle was detected in front."
            ),
            topic='smartbin_pickup'
        )
        resp = messaging.send(msg)
        print('Obstacle notification sent:', resp)
    except Exception as e:
        print('Failed to send obstacle notification:', e)


def send_move_notification(eta_seconds=0):
    try:
        eta_text = f"ETA: {eta_seconds}s" if eta_seconds > 0 else "ETA unknown"
        msg = messaging.Message(
            notification=messaging.Notification(
                title=f"Robot started moving",
                body=f"Robot is moving. {eta_text}"
            ),
            topic='smartbin_pickup'
        )
        resp = messaging.send(msg)
        print('Move notification sent:', resp)
    except Exception as e:
        print('Failed to send move notification:', e)


def send_returned_notification():
    try:
        msg = messaging.Message(
            notification=messaging.Notification(
                title="Robot returned to post",
                body="The robot has successfully returned to its post."
            ),
            topic='smartbin_pickup'
        )
        resp = messaging.send(msg)
        print('Returned notification sent:', resp)
    except Exception as e:
        print('Failed to send returned notification:', e)

# =========================
# STARTUP
# =========================
print("Starting SmartBin...")

stop()
time.sleep(3)

vals = hx.get_raw_data()
BASELINE = sum(vals) / len(vals)

print("System Ready!")

# =========================
# STATE
# =========================
state = "IDLE"
return_mode = False
return_started = False
start_ignore = False
notified = False
obstacle_notified = False

# =========================
# MAIN LOOP
# =========================
try:
    while True:

        # =====================
        # FIREBASE COMMAND LISTENER
        # =====================
        cmd = db.collection("smartbin").document("command").get()

        if cmd.exists:
            action = cmd.to_dict().get("action", "")

            if action == "TRASH_COLLECTED":
                print("📡 RETURN COMMAND RECEIVED")

                stop()
                return_mode = True
                return_started = False
                # mark status as RETURNING for UI
                state = "RETURNING"
                try:
                    db.collection("smartbin").document("status").set({
                        "status": state,
                        "weight": read_weight(),
                        "distance": read_distance()
                    })
                except Exception:
                    pass

                # clear command so it doesn't re-trigger
                db.collection("smartbin").document("command").set({
                    "action": ""
                })

        # =====================
        # RETURN MODE
        # =====================
        if return_mode:
            print("RETURN MODE ACTIVE")

            pwmA.ChangeDutyCycle(50)
            pwmB.ChangeDutyCycle(50)

            l = GPIO.input(LEFT_SENSOR)
            r = GPIO.input(RIGHT_SENSOR)

            # LEAVE BASE FIRST
            if not return_started:
                if l == 1 or r == 1:
                    print("LEFT BASE → START RETURN")
                    return_started = True
                else:
                    forward()
                    continue

            # STOP WHEN BACK ON BLACK
            if l == 0 and r == 0:
                print("RETURN COMPLETE → STOP")

                time.sleep(0.2)
                stop()

                return_mode = False
                return_started = False
                state = "IDLE"
                try:
                    db.collection("smartbin").document("status").set({
                        "status": state,
                        "weight": read_weight(),
                        "distance": read_distance()
                    })
                except Exception:
                    pass
                # notify that robot returned to post
                try:
                    send_returned_notification()
                except Exception:
                    pass
                notified = False
                continue

            # LINE FOLLOW
            if l == 1 and r == 1:
                forward()
            elif l == 1 and r == 0:
                right()
            elif l == 0 and r == 1:
                left()
            else:
                forward()

        # =====================
        # IDLE MODE
        # =====================
        elif state == "IDLE":

            weight = read_weight()
            distance = read_distance()

            print(f"[IDLE] W:{weight:.2f}kg D:{distance:.1f}cm")

            if distance == 999:
                distance = 100

            # WEIGHT TRIGGER
            if weight >= 1.0:
                print("WEIGHT TRIGGERED → FAST MODE")
                pwmA.ChangeDutyCycle(55)
                pwmB.ChangeDutyCycle(55)

                state = "ACTIVE"
                start_ignore = False
                stop()
                # estimate ETA based on top distance reading
                try:
                    eta = int(max(5, distance / SPEED_CM_PER_SEC))
                except Exception:
                    eta = 0
                try:
                    send_move_notification(eta_seconds=eta)
                except Exception:
                    pass
                try:
                    db.collection("smartbin").document("status").set({
                        "status": state,
                        "weight": weight,
                        "distance": distance,
                        "eta_seconds": eta
                    })
                except Exception:
                    pass
                time.sleep(1)

            # ULTRASONIC TRIGGER
            elif distance <= 8:
                print("ULTRASONIC TRIGGERED → SLOW MODE")
                pwmA.ChangeDutyCycle(40)
                pwmB.ChangeDutyCycle(40)

                state = "ACTIVE"
                start_ignore = False
                stop()
                try:
                    eta = int(max(5, distance / SPEED_CM_PER_SEC))
                except Exception:
                    eta = 0
                try:
                    send_move_notification(eta_seconds=eta)
                except Exception:
                    pass
                try:
                    db.collection("smartbin").document("status").set({
                        "status": state,
                        "weight": weight,
                        "distance": distance,
                        "eta_seconds": eta
                    })
                except Exception:
                    pass
                time.sleep(1)

            # SEND DATA TO FIREBASE
            db.collection("smartbin").document("status").set({
                "status": state,
                "weight": weight,
                "distance": distance
            })

        # =====================
        # ACTIVE MODE
        # =====================
        elif state == "ACTIVE":

            l = GPIO.input(LEFT_SENSOR)
            r = GPIO.input(RIGHT_SENSOR)

            # IGNORE START BLACK
            if not start_ignore:
                if l == 1 or r == 1:
                    print("LEFT START → NORMAL ACTIVE")
                    start_ignore = True
                else:
                    forward()
                    continue

            # STOP WHEN BOTH BLACK -> PICKUP READY
            if l == 0 and r == 0:
                print("BOTH SENSORS BLACK → PICKUP_READY")
                stop()
                state = "PICKUP_READY"

                # write PICKUP_READY to Firestore so UI updates
                try:
                    db.collection("smartbin").document("status").set({
                        "status": state,
                        "weight": read_weight(),
                        "distance": read_distance()
                    })
                except Exception:
                    pass

                # send notification once when we reach pickup
                if not notified:
                    print('Sending pickup notification...')
                    send_pickup_notification()
                    notified = True

                continue

            # LINE FOLLOW
            if l == 1 and r == 1:
                forward()
            elif l == 1 and r == 0:
                right()
            elif l == 0 and r == 1:
                left()
            else:
                forward()

        time.sleep(0.003)

except KeyboardInterrupt:
    stop()
    pwmA.stop()
    pwmB.stop()
    GPIO.cleanup()
    print("Stopped")
