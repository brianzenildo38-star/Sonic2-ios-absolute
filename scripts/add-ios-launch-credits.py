#!/usr/bin/env python3
"""Add a compact attribution splash to the iOS launch storyboard."""
from pathlib import Path
import sys

storyboard = Path(sys.argv[1])
source = storyboard.read_text(encoding="utf-8")
if "Sonic 2 Absolute" in source and "Team Forever" in source:
    print("Attribution splash already present.")
    raise SystemExit(0)

anchor = '                        <color key="backgroundColor" xcode11CocoaTouchSystemColor="systemBackgroundColor" cocoaTouchSystemColor="whiteColor"/>'
if anchor not in source:
    raise SystemExit("LaunchScreen storyboard background anchor was not found; refusing to rewrite an unknown layout.")

labels = """                        <subviews>
                            <label opaque="NO" userInteractionEnabled="NO" contentMode="left" text="SONIC 2 ABSOLUTE" textAlignment="center" lineBreakMode="tailTruncation" baselineAdjustment="alignCenters" adjustsFontSizeToFit="YES" translatesAutoresizingMaskIntoConstraints="YES" id="s2a-credit-title">
                                <rect key="frame" x="20" y="245" width="335" height="38"/>
                                <autoresizingMask key="autoresizingMask" flexibleWidth="YES" flexibleTopMargin="YES" flexibleBottomMargin="YES"/>
                                <fontDescription key="fontDescription" type="system" weight="bold" pointSize="23"/>
                                <color key="textColor" red="1" green="1" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
                            </label>
                            <label opaque="NO" userInteractionEnabled="NO" contentMode="left" text="A fan project by Team Forever&#10;Original game: SEGA / Sonic Team&#10;Original RSDK author: Christian &quot;Taxman&quot; Whitehead&#10;RSDKv4 decompilation: RubberDuckyCooly &amp; stxticOVFL&#10;Special thanks to the Retro Engine modding community&#10;&#10;Unofficial, non-profit fan project. Not affiliated with SEGA." textAlignment="center" lineBreakMode="wordWrap" numberOfLines="0" baselineAdjustment="alignCenters" adjustsFontSizeToFit="YES" minimumFontSize="9" translatesAutoresizingMaskIntoConstraints="YES" id="s2a-credit-body">
                                <rect key="frame" x="18" y="290" width="339" height="150"/>
                                <autoresizingMask key="autoresizingMask" flexibleWidth="YES" flexibleTopMargin="YES" flexibleBottomMargin="YES"/>
                                <fontDescription key="fontDescription" type="system" pointSize="11"/>
                                <color key="textColor" red="0.88" green="0.91" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
                            </label>
                        </subviews>
"""
source = source.replace(anchor, '                        <color key="backgroundColor" red="0.035" green="0.055" blue="0.11" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>\n' + labels.rstrip(), 1)
storyboard.write_text(source, encoding="utf-8")
print("Added Team Forever, SEGA/Sonic Team, RSDK and community attribution to the iOS launch splash.")
