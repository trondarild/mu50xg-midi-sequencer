/**
 * MU-50 XG MIDI Sequencer
 * * A multi-track MIDI sequencer with a piano-roll editor and specific controls
 * for the Yamaha MU-50 XG tone module.
 * * Built by Gemini.
 *
 * TODO:
 * - find documentation for all the midi codes involved in the xg standard
 *
 * * LIBRARIES REQUIRED:
 * 1. TheMidiBus: For MIDI communication.
 * 2. ControlP5: For the graphical user interface (GUI).
 * * INSTALLATION:
 * In the Processing IDE, go to Sketch > Import Library... > Add Library...
 * and search for and install both "TheMidiBus" and "ControlP5".
 * * HOW TO USE:
 * 1. Run the sketch.
 * 2. Select your MIDI Input (optional, for recording) and MIDI Output 
 * (your Yamaha MU-50 or other MIDI device) from the dropdowns.
 * 3. Click "Add Track" to create new MIDI tracks.
 * 4. Select a track by clicking its name.
 * 5. Click "Open Piano Roll" to edit the notes for the selected track.
 * 6. In the Piano Roll:
 * - Left-click on the grid to add a note.
 * - Right-click on a note to delete it.
 * - Drag a note to move it.
 * - Drag the right edge of a note to change its duration.
 * 7. Use the transport controls (Play/Stop) at the top.
 * 8. Adjust track parameters (Volume, Pan, Mute, Solo, Instrument) in the track list.
 * 9. Use the "MU-50 XG Control" panel to send specific commands to your synth.
 */

import themidibus.*; // Import TheMidiBus library
import controlP5.*;   // Import ControlP5 library
import java.awt.Frame; // Import for checking window visibility

// =================================================================
// GLOBAL VARIABLES & OBJECTS
// =================================================================

MidiBus midiBus;
ControlP5 cp5;
ControlP5 pianoRollCp5; // Separate ControlP5 instance for the piano roll window

PFont font;

ArrayList<Track> tracks;
int selectedTrackIndex = -1;

// MIDI Device Management
int selectedInputDeviceIndex = -1;
int selectedOutputDeviceIndex = -1;

// Sequencer State
boolean isPlaying = false;
long startTime = 0;
long playheadMillis = 0;
float bpm = 120.0;

// UI & Layout
final int TRACK_HEADER_WIDTH = 200;
final int TRACK_HEIGHT = 80;
final int TRANSPORT_HEIGHT = 60;

PianoRollWindow pianoRollWindow;


// =================================================================
// SETUP - Runs once at the start
// =================================================================

void setup() {
  size(1200, 700, P2D);
  surface.setTitle("MU-50 XG MIDI Sequencer");
  font = createFont("Arial", 12);
  textFont(font);

  tracks = new ArrayList<Track>();

  // Initialize the main GUI controller
  cp5 = new ControlP5(this);

  // Initialize MIDI
  MidiBus.list();
  // Create a new MidiBus instance. The first two arguments are the input and output device indices.
  // We will set these later via the GUI.
  midiBus = new MidiBus(this, selectedInputDeviceIndex, selectedOutputDeviceIndex); 

  setupMainGUI();
  
  // Add a default track to start with
  addTrack();
}

// =================================================================
// DRAW - Main animation loop
// =================================================================

void draw() {
  background(40, 42, 46); // Dark grey background, Logic-like

  drawTransport();
  drawTrackHeaders();
  drawTimeline();

  if (isPlaying) {
    updateSequencer();
  }
}

// =================================================================
// SEQUENCER LOGIC
// =================================================================

void updateSequencer() {
  playheadMillis = millis() - startTime;

  for (Track track : tracks) {
    if (track.isMuted || (isAnyTrackSoloed() && !track.isSoloed)) {
      continue; // Skip muted or non-soloed tracks if others are soloed
    }

    for (Note note : track.notes) {
      long noteStartMillis = note.startTimeTicks;
      long noteEndMillis = note.startTimeTicks + note.durationTicks;

      // Check for Note On
      if (!note.isPlaying && playheadMillis >= noteStartMillis && playheadMillis < noteEndMillis) {
        midiBus.sendNoteOn(track.channel, note.pitch, note.velocity);
        note.isPlaying = true;
      }
      // Check for Note Off
      else if (note.isPlaying && playheadMillis >= noteEndMillis) {
        midiBus.sendNoteOff(track.channel, note.pitch, 0);
        note.isPlaying = false;
      }
    }
  }
}

void togglePlay() {
  isPlaying = !isPlaying;
  if (isPlaying) {
    startTime = millis() - playheadMillis;
    // Turn off any lingering notes before starting
    allNotesOff();
  } else {
    // When stopping, turn off all currently playing notes
    allNotesOff();
    // Reset note playing states
    for (Track t : tracks) {
      for (Note n : t.notes) {
        n.isPlaying = false;
      }
    }
  }
  cp5.getController("play").setLabel(isPlaying ? "Stop" : "Play");
}

void stopSequencer() {
  isPlaying = false;
  playheadMillis = 0;
  allNotesOff();
   for (Track t : tracks) {
      for (Note n : t.notes) {
        n.isPlaying = false;
      }
    }
  cp5.getController("play").setLabel("Play");
}

void allNotesOff() {
  for (int i = 0; i < 16; i++) {
    // MIDI CC 123: All Notes Off
    midiBus.sendControllerChange(i, 123, 0);
  }
}

// Convert BPM to milliseconds per quarter note
float msPerQuarterNote() {
  return 60000.0 / bpm;
}

// Convert milliseconds to pixels for drawing
float millisToPixels(long ms) {
  // Assuming 1 quarter note = 100 pixels
  return (ms / msPerQuarterNote()) * 100.0;
}

// Convert pixels to milliseconds for note placement
long pixelsToMillis(float px) {
  return (long)((px / 100.0) * msPerQuarterNote());
}


// =================================================================
// GUI SETUP & DRAWING
// =================================================================

void setupMainGUI() {
  // --- Transport Controls ---
  cp5.addButton("play")
     .setLabel("Play")
     .setPosition(10, 15)
     .setSize(60, 30)
     .onPress(new CallbackListener() {
       public void controlEvent(CallbackEvent event) {
         togglePlay();
       }
     });

  cp5.addButton("stop")
     .setLabel("Stop")
     .setPosition(80, 15)
     .setSize(60, 30)
     .onPress(new CallbackListener() {
       public void controlEvent(CallbackEvent event) {
         stopSequencer();
       }
     });

  cp5.addNumberbox("bpm")
     .setLabel("BPM")
     .setPosition(150, 15)
     .setSize(80, 30)
     .setRange(40, 240)
     .setValue(120)
     .onChange(new CallbackListener() {
        public void controlEvent(CallbackEvent event) {
          bpm = event.getController().getValue();
        }
     });

  // --- MIDI Device Selectors ---
  String[] inputs = MidiBus.availableInputs();
  String[] outputs = MidiBus.availableOutputs();

  cp5.addScrollableList("inputDevice")
     .setLabel("MIDI Input")
     .setPosition(250, 10)
     .setSize(200, 100)
     .addItems(inputs)
     .setBarHeight(20)
     .setItemHeight(20);

  cp5.addScrollableList("outputDevice")
     .setLabel("MIDI Output")
     .setPosition(470, 10)
     .setSize(200, 100)
     .addItems(outputs)
     .setBarHeight(20)
     .setItemHeight(20);
     
  // --- Track & Editor Controls ---
  cp5.addButton("addTrack")
     .setLabel("Add Track")
     .setPosition(700, 15)
     .setSize(100, 30);
     
  cp5.addButton("openPianoRoll")
     .setLabel("Open Piano Roll")
     .setPosition(810, 15)
     .setSize(120, 30);
     
  // --- MU-50 Control Panel ---
  Group mu50Group = cp5.addGroup("mu50Controls")
    .setLabel("MU-50 XG Control")
    .setBackgroundColor(color(60))
    .setBackgroundHeight(150)
    .setPosition(950, 10)
    .setWidth(240);
    
  // XG System On SysEx message
  cp5.addButton("xgSystemOn")
     .setLabel("XG System ON")
     .setPosition(10, 20)
     .setSize(100, 20)
     .moveTo(mu50Group);

  // Reverb Send (Standard CC 91)
  cp5.addSlider("reverbSend")
     .setLabel("Reverb Send")
     .setPosition(10, 50)
     .setSize(100, 20)
     .setRange(0, 127)
     .setValue(40)
     .moveTo(mu50Group);
     
  // Chorus Send (Standard CC 93)
  cp5.addSlider("chorusSend")
     .setLabel("Chorus Send")
     .setPosition(10, 80)
     .setSize(100, 20)
     .setRange(0, 127)
     .setValue(0)
     .moveTo(mu50Group);
     
  // Filter Cutoff (Standard CC 74)
  cp5.addSlider("filterCutoff")
     .setLabel("Filter Cutoff")
     .setPosition(120, 50)
     .setSize(100, 20)
     .setRange(0, 127)
     .setValue(64)
     .moveTo(mu50Group);
     
  // Filter Resonance (Standard CC 71)
  cp5.addSlider("filterResonance")
     .setLabel("Filter Reso")
     .setPosition(120, 80)
     .setSize(100, 20)
     .setRange(0, 127)
     .setValue(64)
     .moveTo(mu50Group);
     
  // Reverb Type (XG SysEx)
  cp5.addSlider("reverbType")
     .setLabel("Reverb Type (SysEx)")
     .setPosition(10, 110)
     .setSize(210, 20)
     .setRange(0, 7)
     .setNumberOfTickMarks(8)
     .setSliderMode(Slider.FLEXIBLE)
     .setValue(0)
     .moveTo(mu50Group);
}

void drawTransport() {
  fill(60);
  noStroke();
  rect(0, 0, width, TRANSPORT_HEIGHT);
  stroke(20);
  line(0, TRANSPORT_HEIGHT, width, TRANSPORT_HEIGHT);
}

void drawTrackHeaders() {
  for (int i = 0; i < tracks.size(); i++) {
    int y = TRANSPORT_HEIGHT + i * TRACK_HEIGHT;
    fill(i == selectedTrackIndex ? color(80, 90, 110) : color(70));
    stroke(50);
    rect(0, y, TRACK_HEADER_WIDTH, TRACK_HEIGHT);

    // Track Name
    fill(220);
    textAlign(LEFT, TOP);
    text("Track " + (i + 1), 10, y + 5);
  }
}

void drawTimeline() {
  int timelineY = TRANSPORT_HEIGHT;
  for (int i = 0; i < tracks.size(); i++) {
    int trackY = timelineY + i * TRACK_HEIGHT;
    
    // Draw track background
    fill(i % 2 == 0 ? 50 : 55);
    noStroke();
    rect(TRACK_HEADER_WIDTH, trackY, width - TRACK_HEADER_WIDTH, TRACK_HEIGHT);
    
    // Draw notes for this track
    if (tracks.get(i) != null) {
      Track t = tracks.get(i);
      for (Note note : t.notes) {
        float x = TRACK_HEADER_WIDTH + millisToPixels(note.startTimeTicks);
        float w = millisToPixels(note.durationTicks);
        // Map pitch to a y-position within the track rect (simplified)
        float noteY = trackY + TRACK_HEIGHT - map(note.pitch, 0, 127, 0, TRACK_HEIGHT);
        
        fill(100, 180, 255, 200); // Semi-transparent blue for notes
        stroke(50, 120, 200);
        rect(x, noteY, w, 5); // Fixed height for simplicity in main view
      }
    }
  }
  
  // Draw Playhead
  if (isPlaying) {
    float playheadX = TRACK_HEADER_WIDTH + millisToPixels(playheadMillis);
    stroke(255, 0, 0); // Red playhead
    strokeWeight(2);
    line(playheadX, TRANSPORT_HEIGHT, playheadX, height);
    strokeWeight(1);
  }
}

// =================================================================
// GUI EVENT HANDLERS (ControlP5)
// =================================================================

public void controlEvent(ControlEvent theEvent) {
  if(theEvent.isController()) {
    String name = theEvent.getController().getName();
    
    if (name.equals("inputDevice")) {
      selectedInputDeviceIndex = (int)theEvent.getController().getValue();
      midiBus.close();
      midiBus = new MidiBus(this, selectedInputDeviceIndex, selectedOutputDeviceIndex);
      println("Selected MIDI Input: " + MidiBus.availableInputs()[selectedInputDeviceIndex]);
    } 
    else if (name.equals("outputDevice")) {
      selectedOutputDeviceIndex = (int)theEvent.getController().getValue();
      midiBus.close();
      midiBus = new MidiBus(this, selectedInputDeviceIndex, selectedOutputDeviceIndex);
      println("Selected MIDI Output: " + MidiBus.availableOutputs()[selectedOutputDeviceIndex]);
    }
    // --- Handle MU-50 controls for the selected track ---
    else if (selectedTrackIndex != -1) {
      Track selectedTrack = tracks.get(selectedTrackIndex);
      if (name.equals("reverbSend")) {
        midiBus.sendControllerChange(selectedTrack.channel, 91, (int)theEvent.getController().getValue());
      }
      else if (name.equals("chorusSend")) {
        midiBus.sendControllerChange(selectedTrack.channel, 93, (int)theEvent.getController().getValue());
      }
      else if (name.equals("filterCutoff")) {
        midiBus.sendControllerChange(selectedTrack.channel, 74, (int)theEvent.getController().getValue());
      }
      else if (name.equals("filterResonance")) {
        midiBus.sendControllerChange(selectedTrack.channel, 71, (int)theEvent.getController().getValue());
      }
      else if (name.equals("reverbType")) {
        sendReverbTypeSysEx((int)theEvent.getController().getValue());
      }
    }
  }
}

// Button click handlers (name must match button name)
public void addTrack() {
  if (tracks.size() < 16) {
    tracks.add(new Track(tracks.size()));
    if(selectedTrackIndex == -1) selectedTrackIndex = 0;
  } else {
    println("Maximum of 16 tracks reached.");
  }
}

public void openPianoRoll() {
  if (selectedTrackIndex != -1) {
    if (pianoRollWindow == null || !pianoRollWindow.isSketchVisible()) {
      pianoRollWindow = new PianoRollWindow(tracks.get(selectedTrackIndex));
    } else {
      pianoRollWindow.setTrack(tracks.get(selectedTrackIndex));
    }
  } else {
    println("Please select a track first.");
  }
}

public void xgSystemOn() {
  // SysEx message for Yamaha XG System On
  // F0 43 10 4C 00 00 7E 00 F7
  byte[] xgOnMessage = {
    (byte)0xF0, // Start of SysEx
    (byte)0x43, // Yamaha ID
    (byte)0x10, // Device Number 0
    (byte)0x4C, // XG Model ID
    (byte)0x00, // Address High
    (byte)0x00, // Address Mid
    (byte)0x7E, // Address Low (System)
    (byte)0x00, // Data (XG ON)
    (byte)0xF7  // End of SysEx
  };
  midiBus.sendMessage(xgOnMessage);
  println("Sent XG System ON message.");
}

public void sendReverbTypeSysEx(int typeValue) {
    // This function sends a SysEx message to change the Reverb Type.
    // The address for Reverb Type is 02 01 00.
    // The data value needs a high and low nibble. We'll map our slider value to valid types.
    
    // MSB and LSB for reverb types (from MU50 manual)
    int[][] reverbTypes = {
      {1, 0}, // Hall1
      {1, 1}, // Hall2
      {2, 0}, // Room1
      {2, 1}, // Room2
      {2, 2}, // Room3
      {3, 0}, // Stage1
      {3, 1}, // Stage2
      {4, 0}  // Plate
    };
    
    if (typeValue >= reverbTypes.length) return;
    
    int msb = reverbTypes[typeValue][0];
    int lsb = reverbTypes[typeValue][1];

    byte[] reverbTypeMessage = {
        (byte)0xF0, // Start of SysEx
        (byte)0x43, // Yamaha ID
        (byte)0x10, // Device Number 0
        (byte)0x4C, // XG Model ID
        (byte)0x02, // Address High (Effect)
        (byte)0x01, // Address Mid (Reverb)
        (byte)0x00, // Address Low (Type)
        (byte)msb,  // Data MSB
        (byte)lsb,  // Data LSB
        (byte)0xF7  // End of SysEx
    };
    midiBus.sendMessage(reverbTypeMessage);
    println("Sent Reverb Type SysEx: " + msb + ", " + lsb);
}


// =================================================================
// MOUSE & KEYBOARD INPUT
// =================================================================

void mousePressed() {
  // Check for track selection
  if (mouseX > 0 && mouseX < TRACK_HEADER_WIDTH && mouseY > TRANSPORT_HEIGHT) {
    int clickedIndex = (mouseY - TRANSPORT_HEIGHT) / TRACK_HEIGHT;
    if (clickedIndex < tracks.size()) {
      selectedTrackIndex = clickedIndex;
      println("Selected Track: " + (selectedTrackIndex + 1));
    }
  }
}

// =================================================================
// UTILITY FUNCTIONS
// =================================================================

boolean hasSoloTracks() {
  for (Track t : tracks) {
    if (t.isSoloed) return true;
  }
  return false;
}

boolean isAnyTrackSoloed() {
    return hasSoloTracks();
}

// =================================================================
// Note Class
// =================================================================
class Note {
  int pitch;
  int velocity;
  long startTimeTicks;
  long durationTicks;
  boolean isPlaying = false;

  Note(int p, int v, long start, long dur) {
    pitch = p;
    velocity = v;
    startTimeTicks = start;
    durationTicks = dur;
  }
  
  // Check if a point (mx, my) is inside the note's rectangle representation
  boolean contains(float mx, float my, float gridOffsetX, float gridOffsetY, float noteWidth, float noteHeight) {
    float x = gridOffsetX + millisToPixels(startTimeTicks);
    float y = gridOffsetY + (127 - pitch) * noteHeight;
    float w = millisToPixels(durationTicks);
    float h = noteHeight;
    return (mx >= x && mx <= x + w && my >= y && my <= y + h);
  }
}

// =================================================================
// Track Class
// =================================================================
class Track {
  ArrayList<Note> notes;
  String name = "New Track";
  int channel;
  int program = 0; // Acoustic Grand Piano by default
  int volume = 100;
  int pan = 64;
  boolean isMuted = false;
  boolean isSoloed = false;
  
  // GUI elements for this track
  Button muteButton, soloButton;
  Knob volumeKnob, panKnob;
  Textfield nameField;
  Numberbox programBox;

  Track(int ch) {
    notes = new ArrayList<Note>();
    channel = ch;
    name = GM.getName(0, program); // Get name from GM list
    
    // Create GUI elements for this track header
    int y = TRANSPORT_HEIGHT + ch * TRACK_HEIGHT;
    
    nameField = cp5.addTextfield("name" + ch)
      .setText(name)
      .setPosition(5, y + 25)
      .setSize(100, 20)
      .setAutoClear(false)
      .onChange(new CallbackListener() {
         public void controlEvent(CallbackEvent event) {
           name = event.getController().getStringValue();
         }
      });
      
    muteButton = cp5.addButton("mute" + ch)
      .setLabel("M")
      .setPosition(110, y + 5)
      .setSize(20, 20)
      .onPress(new CallbackListener() {
         public void controlEvent(CallbackEvent event) {
           isMuted = !isMuted;
           event.getController().setColorBackground(isMuted ? color(200, 50, 50) : color(100));
         }
      });
      
    soloButton = cp5.addButton("solo" + ch)
      .setLabel("S")
      .setPosition(135, y + 5)
      .setSize(20, 20)
      .onPress(new CallbackListener() {
         public void controlEvent(CallbackEvent event) {
           isSoloed = !isSoloed;
           event.getController().setColorBackground(isSoloed ? color(255, 200, 0) : color(100));
         }
      });
      
    volumeKnob = cp5.addKnob("volume" + ch)
      .setLabel("Vol")
      .setRange(0, 127)
      .setValue(volume)
      .setPosition(110, y + 30)
      .setRadius(15)
      .onChange(new CallbackListener() {
         public void controlEvent(CallbackEvent event) {
           volume = (int)event.getController().getValue();
           midiBus.sendControllerChange(channel, 7, volume); // CC 7 is Volume
         }
      });
      
    panKnob = cp5.addKnob("pan" + ch)
      .setLabel("Pan")
      .setRange(0, 127)
      .setValue(pan)
      .setPosition(150, y + 30)
      .setRadius(15)
      .onChange(new CallbackListener() {
         public void controlEvent(CallbackEvent event) {
           pan = (int)event.getController().getValue();
           midiBus.sendControllerChange(channel, 10, pan); // CC 10 is Pan
         }
      });
      
    programBox = cp5.addNumberbox("program" + ch)
      .setLabel("Inst.")
      .setRange(0, 127)
      .setValue(program)
      .setPosition(5, y + 50)
      .setSize(80, 20)
      .onChange(new CallbackListener() {
         public void controlEvent(CallbackEvent event) {
           program = (int)event.getController().getValue();
           midiBus.sendMessage(192 + channel, program, 0); 
           name = GM.getName(0, program); // Update name based on new program
           nameField.setText(name);
         }
      });
  }
}

// =================================================================
// PianoRollWindow Class (Runs in a separate PApplet/Window)
// =================================================================
class PianoRollWindow extends PApplet {
  Track currentTrack;
  boolean isClosed = false;
  
  // Grid properties
  float noteHeight = 12;
  float noteWidthPerQuarter = 100;
  float offsetX = 0, offsetY = 0;
  
  // Note editing state
  Note selectedNote = null;
  boolean isDraggingNote = false;
  boolean isResizingNote = false;
  float dragStartX, dragStartY;
  long originalNoteStart, originalNoteDuration;
  
  PianoRollWindow(Track t) {
    super();
    this.currentTrack = t;
    String[] args = {"Piano Roll"};
    PApplet.runSketch(args, this);
  }
  
  public void settings() {
    size(1000, 600, P2D);
  }
  
  public void setup() {
    surface.setTitle("Piano Roll - Track: " + (currentTrack.channel + 1));
    pianoRollCp5 = new ControlP5(this);
    pianoRollCp5.addLabel("trackLabel").setPosition(10,10).setText("Track: " + currentTrack.name);
  }
  
  // FIXED: This method overrides the default exit behavior to prevent the main app from closing.
  @Override
  public void exit() {
    println("Piano Roll window closing...");
    isClosed = true;
    noLoop(); // Stop the draw loop of this PApplet
    Frame frame = (Frame) ((processing.awt.PSurfaceAWT.SmoothCanvas)surface.getNative()).getFrame();
    frame.setVisible(false); // Hide the frame
    frame.dispose(); // Release windowing system resources
  }
  
  public void setTrack(Track t) {
    this.currentTrack = t;
    surface.setTitle("Piano Roll - Track: " + (currentTrack.channel + 1));
    if(pianoRollCp5.getController("trackLabel") != null) {
        pianoRollCp5.getController("trackLabel").setStringValue("Track: " + t.name);
    }
  }
  
  public boolean isSketchVisible() {
    if (isClosed || surface == null) {
        return false;
    }
    // This robustly checks if the underlying AWT frame of the PApplet is visible.
    try {
        Frame frame = (Frame) ((processing.awt.PSurfaceAWT.SmoothCanvas)surface.getNative()).getFrame();
        return frame.isVisible();
    } catch (Exception e) {
        // If the surface has been disposed, this can throw an error.
        return false;
    }
  }

  public void draw() {
    background(50);
    drawGrid();
    drawNotes();
  }
  
  void drawGrid() {
    // Draw piano keys
    for (int i = 0; i < 128; i++) {
      float y = (127 - i) * noteHeight - offsetY;
      int pitch = i % 12;
      
      // White keys
      if (pitch == 0 || pitch == 2 || pitch == 4 || pitch == 5 || pitch == 7 || pitch == 9 || pitch == 11) {
        fill(240);
      } else { // Black keys
        fill(80);
      }
      noStroke();
      rect(0, y, 60, noteHeight);
      
      // Key separators
      stroke(150);
      line(0, y, 60, y);
    }
    
    // Draw time grid
    stroke(70);
    for (int i = 0; i < 50; i++) { // Draw 50 beats
      float x = 60 + i * noteWidthPerQuarter - offsetX;
      line(x, 0, x, height);
    }
    
    // Draw pitch grid
    stroke(60);
    for (int i = 0; i < 128; i++) {
      float y = (127 - i) * noteHeight - offsetY;
      line(60, y, width, y);
    }
  }
  
  void drawNotes() {
    for (Note note : currentTrack.notes) {
      float x = 60 + millisToPixels(note.startTimeTicks) - offsetX;
      float y = (127 - note.pitch) * noteHeight - offsetY;
      float w = millisToPixels(note.durationTicks);
      
      if (note == selectedNote) {
        fill(255, 150, 0); // Highlight selected note
      } else {
        fill(100, 180, 255);
      }
      stroke(20);
      rect(x, y, w, noteHeight);
    }
  }
  
  public void mousePressed() {
    if (mouseButton == LEFT) {
      selectedNote = null;
      isDraggingNote = false;
      isResizingNote = false;

      // Check if clicking on an existing note
      for (int i = currentTrack.notes.size() - 1; i >= 0; i--) {
        Note note = currentTrack.notes.get(i);
        float x = 60 + millisToPixels(note.startTimeTicks) - offsetX;
        float y = (127 - note.pitch) * noteHeight - offsetY;
        float w = millisToPixels(note.durationTicks);

        if (mouseX > x && mouseX < x + w && mouseY > y && mouseY < y + noteHeight) {
          selectedNote = note;
          
          // Check if resizing (clicking on the last 5 pixels of the note)
          if (mouseX > x + w - 5) {
            isResizingNote = true;
          } else {
            isDraggingNote = true;
          }
          
          dragStartX = mouseX;
          dragStartY = mouseY;
          originalNoteStart = note.startTimeTicks;
          originalNoteDuration = note.durationTicks;
          return;
        }
      }
      
      // If not clicking a note, add a new one
      if (mouseX > 60) {
        int pitch = 127 - (int)((mouseY + offsetY) / noteHeight);
        long startTime = pixelsToMillis(mouseX - 60 + offsetX);
        // Snap to grid (nearest quarter note)
        startTime = (startTime / (long)msPerQuarterNote()) * (long)msPerQuarterNote();
        
        long duration = (long)msPerQuarterNote(); // Default to 1 quarter note
        
        if (pitch >= 0 && pitch <= 127) {
            Note newNote = new Note(pitch, 100, startTime, duration);
            currentTrack.notes.add(newNote);
            selectedNote = newNote;
        }
      }
    } else if (mouseButton == RIGHT) {
      // Delete note on right click
      for (int i = currentTrack.notes.size() - 1; i >= 0; i--) {
        Note note = currentTrack.notes.get(i);
        float x = 60 + millisToPixels(note.startTimeTicks) - offsetX;
        float y = (127 - note.pitch) * noteHeight - offsetY;
        float w = millisToPixels(note.durationTicks);

        if (mouseX > x && mouseX < x + w && mouseY > y && mouseY < y + noteHeight) {
          currentTrack.notes.remove(i);
          return;
        }
      }
    }
  }
  
  public void mouseDragged() {
    if (selectedNote != null) {
      float dx = mouseX - dragStartX;
      float dy = mouseY - dragStartY;
      
      if (isDraggingNote) {
        // Move note
        long timeOffset = pixelsToMillis(dx);
        int pitchOffset = -(int)round(dy / noteHeight);
        
        long newStartTime = originalNoteStart + timeOffset;
        newStartTime = (long)max(0, newStartTime);
        
        // Snap time to grid
        long quarter = (long)msPerQuarterNote();
        newStartTime = (newStartTime + quarter/2) / quarter * quarter;
        
        selectedNote.startTimeTicks = newStartTime;
        selectedNote.pitch = constrain(selectedNote.pitch + pitchOffset, 0, 127);
        
        // To prevent continuous pitch change, reset drag start Y
        if (pitchOffset != 0) {
            dragStartY = mouseY;
        }
        
      } else if (isResizingNote) {
        // Resize note
        long durationOffset = pixelsToMillis(dx);
        long newDuration = originalNoteDuration + durationOffset;
        
        // Snap duration to grid
        long quarter = (long)msPerQuarterNote();
        newDuration = (newDuration + quarter/2) / quarter * quarter;
        
        selectedNote.durationTicks = (long) max(quarter/4, newDuration); // Minimum duration of 16th note
      }
    }
  }
}

// =================================================================
// GM Class - General MIDI Instrument Names
// =================================================================
static class GM {
  static String[] instrumentNames = {
    "Acoustic Grand Piano", "Bright Acoustic Piano", "Electric Grand Piano", "Honky-tonk Piano",
    "Electric Piano 1", "Electric Piano 2", "Harpsichord", "Clavinet", "Celesta", "Glockenspiel",
    "Music Box", "Vibraphone", "Marimba", "Xylophone", "Tubular Bells", "Dulcimer", "Drawbar Organ",
    "Percussive Organ", "Rock Organ", "Church Organ", "Reed Organ", "Accordion", "Harmonica",
    "Tango Accordion", "Acoustic Guitar (nylon)", "Acoustic Guitar (steel)", "Electric Guitar (jazz)",
    "Electric Guitar (clean)", "Electric Guitar (muted)", "Overdriven Guitar", "Distortion Guitar",
    "Guitar Harmonics", "Acoustic Bass", "Electric Bass (finger)", "Electric Bass (pick)",
    "Fretless Bass", "Slap Bass 1", "Slap Bass 2", "Synth Bass 1", "Synth Bass 2", "Violin", "Viola",
    "Cello", "Contrabass", "Tremolo Strings", "Pizzicato Strings", "Orchestral Harp", "Timpani",
    "String Ensemble 1", "String Ensemble 2", "Synth Strings 1", "Synth Strings 2", "Choir Aahs",
    "Voice Oohs", "Synth Voice", "Orchestra Hit", "Trumpet", "Trombone", "Tuba", "Muted Trumpet",
    "French Horn", "Brass Section", "Synth Brass 1", "Synth Brass 2", "Soprano Sax", "Alto Sax",
    "Tenor Sax", "Baritone Sax", "Oboe", "English Horn", "Bassoon", "Clarinet", "Piccolo", "Flute",
    "Recorder", "Pan Flute", "Blown Bottle", "Shakuhachi", "Whistle", "Ocarina", "Lead 1 (square)",
    "Lead 2 (sawtooth)", "Lead 3 (calliope)", "Lead 4 (chiff)", "Lead 5 (charang)", "Lead 6 (voice)",
    "Lead 7 (fifths)", "Lead 8 (bass + lead)", "Pad 1 (new age)", "Pad 2 (warm)", "Pad 3 (polysynth)",
    "Pad 4 (choir)", "Pad 5 (bowed)", "Pad 6 (metallic)", "Pad 7 (halo)", "Pad 8 (sweep)",
    "FX 1 (rain)", "FX 2 (soundtrack)", "FX 3 (crystal)", "FX 4 (atmosphere)", "FX 5 (brightness)",
    "FX 6 (goblins)", "FX 7 (echoes)", "FX 8 (sci-fi)", "Sitar", "Banjo", "Shamisen", "Koto",
    "Kalimba", "Bag pipe", "Fiddle", "Shanai", "Tinkle Bell", "Agogo", "Steel Drums", "Woodblock",
    "Taiko Drum", "Melodic Tom", "Synth Drum", "Reverse Cymbal", "Guitar Fret Noise", "Breath Noise",
    "Seashore", "Bird Tweet", "Telephone Ring", "Helicopter", "Applause", "Gunshot"
  };

  public static String getName(int bank, int program) {
    if (bank == 0 && program >= 0 && program < instrumentNames.length) {
      return instrumentNames[program];
    }
    return "Unknown";
  }
}
