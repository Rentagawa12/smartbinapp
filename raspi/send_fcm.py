#!/usr/bin/env python3
"""
Simple FCM sender for Raspberry Pi using firebase-admin

Usage:
  pip install firebase-admin
  python send_fcm.py <token|topic:mytopic> "Title" "Body"

Place your service account JSON near this script and update the path.
"""
import sys
import firebase_admin
from firebase_admin import credentials, messaging

SERVICE_ACCOUNT = 'serviceAccountKey.json'  # update path if needed

def init_app():
    cred = credentials.Certificate(SERVICE_ACCOUNT)
    firebase_admin.initialize_app(cred)

def send_to_token(token, title, body):
    message = messaging.Message(
        notification=messaging.Notification(title=title, body=body),
        token=token,
    )
    resp = messaging.send(message)
    print('Sent:', resp)

def send_to_topic(topic, title, body):
    message = messaging.Message(
        notification=messaging.Notification(title=title, body=body),
        topic=topic,
    )
    resp = messaging.send(message)
    print('Sent to topic:', resp)

if __name__ == '__main__':
    if len(sys.argv) < 4:
        print('Usage: python send_fcm.py <token|topic:mytopic> "Title" "Body"')
        sys.exit(1)

    target = sys.argv[1]
    title = sys.argv[2]
    body = sys.argv[3]

    init_app()

    if target.startswith('topic:'):
        send_to_topic(target.split(':', 1)[1], title, body)
    else:
        send_to_token(target, title, body)
