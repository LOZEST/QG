-- QG Sync : reçoit les liens qgsync:// envoyés par le site QG Prépa
-- et lance la synchro avec Calendrier et Rappels (script qgsync.js).

on qgScript()
	return (POSIX path of (path to me)) & "Contents/Resources/qgsync.js"
end qgScript

on open location theURL
	try
		-- le lien est court (les données passent par le presse-papiers) ; le script rouvre lui-même le site
		set reste to do shell script "/usr/bin/osascript -l JavaScript " & quoted form of qgScript() & " " & quoted form of theURL
		if reste is not "" then display dialog reste buttons {"OK"} default button "OK" with title "QG Sync"
	on error errMsg
		display dialog "La synchro a échoué :" & return & errMsg buttons {"OK"} default button "OK" with title "QG Sync"
	end try
end open location

on run
	try
		set msg to do shell script "/usr/bin/osascript -l JavaScript " & quoted form of qgScript()
	on error errMsg
		set msg to "Problème : " & errMsg
	end try
	if msg starts with "{" and msg does not contain "\"err\":[\"" then set msg to "QG Sync est prêt."
	display dialog msg buttons {"OK"} default button "OK" with title "QG Sync"
end run
