# Archived source assets

This directory preserves testgpt-specific studio/crowd assets and an exact HTML source snapshot.
The 90 shared model files used by the active build already exist under
../../ios-app/www/models in this repository; the asset manifest records their
exact shared blob hashes to avoid duplicating the large model pack.

Run the converter from the godot/ folder with both source directories:
the shared ios-app model folder and source_assets/testgpt_models.
