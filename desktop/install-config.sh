#!/bin/bash
# Vespera desktop settings: what startx runs, the JWM menu and look,
# and xterm defaults. Run inside the new system by 16-desktop.sh.
set -euo pipefail

# What "startx" starts.
cat > /etc/X11/app-defaults/xinitrc << "EOF"
#!/bin/sh
# Vespera Linux: started by startx.
[ -f /etc/X11/Xresources ] && xrdb -merge /etc/X11/Xresources
[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources"
xsetroot -cursor_name left_ptr
exec jwm
EOF
chmod 755 /etc/X11/app-defaults/xinitrc

cat > /etc/X11/Xresources << "EOF"
! Vespera Linux defaults for X programs
XTerm*faceName:        DejaVu Sans Mono
XTerm*faceSize:        10
XTerm*background:      #1b2029
XTerm*foreground:      #d6dbe3
XTerm*cursorColor:     #d08a3a
XTerm*scrollBar:       false
XTerm*saveLines:       2000
XTerm*selectToClipboard: true
XTerm*termName:        xterm-256color
EOF

# The menu's "Web browser": Pale Moon (64-bit version) on PCs with enough
# memory for it, otherwise the very light Dillo.
cat > /usr/bin/vespera-browser << "EOF"
#!/bin/sh
# Vespera Linux: start the web browser that suits this PC. Pale Moon needs
# about 200 MB of RAM; below that (and on the 32-bit version) Dillo is used.
mem_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
if [ -x /usr/bin/palemoon ] && [ "$mem_kb" -ge 200000 ]; then
    exec /usr/bin/palemoon "$@"
fi
exec dillo "$@"
EOF
chmod 755 /usr/bin/vespera-browser

# JWM: menu, taskbar, colours. JWM is built without Pango, so it can only
# use the X server's own fonts: "fixed" is the one that is always there.
cat > /etc/system.jwmrc << "EOF"
<?xml version="1.0"?>
<JWM>
    <RootMenu onroot="13" height="0">
        <Program label="Terminal">xterm</Program>
        <Program label="Files">xfe</Program>
        <Program label="Web browser">vespera-browser</Program>
        <Program label="Light web browser (Dillo)">dillo</Program>
        <Program label="Text editor">xfw</Program>
        <Program label="Calculator">xcalc</Program>
        <Program label="Music">vespera-play</Program>
        <Separator/>
        <Program label="Volume">xterm -title Volume -geometry 100x24 -e alsamixer</Program>
        <Program label="Wi-Fi">xterm -title Wi-Fi -geometry 80x24 -e vespera-wifi</Program>
        <Program label="Keyboard layout">xterm -title Keyboard -geometry 80x32 -e vespera-keyboard</Program>
        <Program label="Task manager">xterm -title "Task manager" -geometry 100x30 -e htop</Program>
        <Separator/>
        <Restart label="Restart desktop"/>
        <Exit label="Log out" confirm="true"/>
    </RootMenu>

    <Tray x="0" y="-1" height="26" autohide="off">
        <TrayButton label=" Vespera ">root:1</TrayButton>
        <Spacer width="4"/>
        <TaskList maxwidth="220"/>
        <Dock/>
        <Clock format="%a %d %b  %H:%M"/>
        <Spacer width="6"/>
    </Tray>

    <WindowStyle>
        <Font>fixed</Font>
        <Width>3</Width>
        <Height>22</Height>
        <Corner>0</Corner>
        <Foreground>#9aa4b2</Foreground>
        <Background>#2a3240</Background>
        <Outline>#151a22</Outline>
        <Active>
            <Foreground>#ffffff</Foreground>
            <Background>#3b4a63</Background>
            <Outline>#151a22</Outline>
        </Active>
    </WindowStyle>
    <TrayStyle>
        <Font>fixed</Font>
        <Background>#1f2530</Background>
        <Foreground>#d6dbe3</Foreground>
    </TrayStyle>
    <TaskListStyle>
        <Font>fixed</Font>
        <Foreground>#b7bfcb</Foreground>
        <Background>#262d39</Background>
        <Active>
            <Foreground>#ffffff</Foreground>
            <Background>#3b4a63</Background>
        </Active>
    </TaskListStyle>
    <MenuStyle>
        <Font>fixed</Font>
        <Foreground>#d6dbe3</Foreground>
        <Background>#1f2530</Background>
        <Outline>#151a22</Outline>
        <Active>
            <Foreground>#1f2530</Foreground>
            <Background>#d08a3a</Background>
        </Active>
    </MenuStyle>
    <PopupStyle>
        <Font>fixed</Font>
        <Foreground>#1f2530</Foreground>
        <Background>#e9dfc8</Background>
    </PopupStyle>

    <Desktops width="2" height="1">
        <Background type="solid">#2c3a4f</Background>
    </Desktops>

    <FocusModel>click</FocusModel>
    <SnapMode distance="10">border</SnapMode>
    <MoveMode>opaque</MoveMode>
    <ResizeMode>outline</ResizeMode>
    <DoubleClickSpeed>400</DoubleClickSpeed>

    <Key mask="A" key="Tab">nextstacked</Key>
    <Key mask="A" key="F4">close</Key>
    <Key mask="A" key="F2">window</Key>
    <Key mask="CA" key="t">exec:xterm</Key>
    <Key mask="CA" key="Right">rdesktop</Key>
    <Key mask="CA" key="Left">ldesktop</Key>
    <Key key="Print">exec:scrot ~/screenshot-%Y-%m-%d-%H%M%S.png</Key>
</JWM>
EOF
jwm -p   # check the file; prints errors and fails if it is invalid

fc-cache -f

# Tell people how to start the desktop.
sed -i '/startx/d' /etc/issue
sed -i '$ i After you log in, the desktop starts by itself (or type startx).' /etc/issue
echo "Desktop settings installed."
