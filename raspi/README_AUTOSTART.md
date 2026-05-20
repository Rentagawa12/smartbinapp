Auto-start instructions for SmartBin on Raspberry Pi

1. Copy the service file to systemd directory (on the Pi):

   sudo cp smartbin.service /etc/systemd/system/

2. Adjust paths inside `/etc/systemd/system/smartbin.service` if your project is located elsewhere. The file uses:

   WorkingDirectory=/home/pi/smartbin_app/raspi
   ExecStart=/usr/bin/python3 /home/pi/smartbin_app/raspi/final_output5.py

3. Make the wrapper executable (optional):

   chmod +x run_final_output.sh

4. Reload systemd, enable and start the service:

   sudo systemctl daemon-reload
   sudo systemctl enable smartbin.service
   sudo systemctl start smartbin.service

5. Check status and logs:

   sudo systemctl status smartbin.service
   sudo journalctl -u smartbin.service -f

6. Manual run (for debugging):

   ./run_final_output.sh

Notes:
- The service runs as user `pi`. Change `User=` in the service file if needed.
- If your Python dependencies require a virtualenv, update `ExecStart` to activate it or point to the virtualenv Python.
