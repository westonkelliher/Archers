# Archers

## Play locally (keyboard/mouse + GameCube controllers)
- `./play.sh` — then pick **Versus** or **Co-op Campaign**.
- GameCube adapter: set its switch to **Wii U / Switch**, plug in, press **Start** to join.
  - First time on a machine: `tools/setup-gamecube.sh`.
  - Stick: move. C-stick: pull back to draw (arrow flies the opposite way), let go to fire (or hold R / Z / A). Upgrades: stick up/down, A.
- Campaign: 12 stages, 3 bosses, 1-4+ players. Stand on a fallen friend's grave to revive them.


## Setup

- **Windows Only**: Create The *gamenite* Folder
    - In **C:\Users\** create a new folder called **gamenite**
    - Right click on the **gamenite** folder and click **Properties**
    - Go to **Security** tab
    - Click the **Edit** button under the **Group or user names:** section
    - Select **Users** in the **Group or user names:** section of the new window
    - Check the box for **Full Control** and click **Apply**
    - Press **Ok** on both popup boxes
- **Linux Only**: Create the *requin* directory
    - `sudo mkdir /home/requin`
    - `sudo chown <your_username> /home/requin`

## Run the Test Controlpads Server
- install node if you don’t have it already
- Clone this repository: https://github.com/RecBox-Games/controlpad_test_server
- navigate to your checkout (either in terminal, cmdline, or powershell) and run `npm install`
- run the test server
    - **Windows:** `./start.bat`
    - **Linux:** `./start.sh`
