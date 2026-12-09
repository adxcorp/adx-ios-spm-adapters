//
//  ADXMintegralInterstitialAd.m
//  ADXLibrary-Mintegral
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import "ADXMintegralInterstitialAd.h"
#import "ADXMintegralAdapter.h"

#import <ADXLibrary/ADXAdLogEvent.h>
#import <MTGSDKNewInterstitial/MTGNewInterstitialAdManager.h>

@interface ADXMintegralInterstitialAd () <MTGNewInterstitialAdDelegate>
@property (strong) MTGNewInterstitialAdManager *interstitialAd;
@property (assign) BOOL loading;
@property (assign) BOOL adLoaded;
@property (assign) BOOL presenting;
@end

@implementation ADXMintegralInterstitialAd

@synthesize delegate;
@synthesize adNetworkInfo;

- (BOOL)isLoaded {
    return self.adLoaded && [self.interstitialAd isAdReady];
}

- (void)loadAdWithMediationData:(ADXMediationData *)mediation {
    ADXDebugLog(@"loadAdWithMediationData");
    if (self.loading || self.presenting) {
        return;
    }

    self.adLoaded = NO;
    self.interstitialAd = nil;

    NSDictionary *configuration = mediation.customEventParams;
    id placementValue = configuration[@"placement_id"];
    NSString *placementId = [placementValue isKindOfClass:NSString.class] ? placementValue : @"";
    NSString *unitId = configuration[@"ad_unit_id"];
    if (![unitId isKindOfClass:NSString.class] || !unitId.length) {
        NSError *error = [NSError errorWithDomain:ADXMintegralErrorDomain
                                             code:ADXAdErrorInvalidRequest
                                      description:@"Mintegral interstitial requires ad_unit_id."];
        [self didFailToLoadAd:error];
        return;
    }

    self.loading = YES;
    __weak typeof(self) weakSelf = self;
    [ADXMintegralAdapter initializeSdkWithConfiguration:configuration
                                      completionHandler:^(BOOL success, NSError * _Nullable error) {
        __strong typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (!success) {
            [strongSelf didFailToLoadAd:error ?: [NSError errorWithDomain:ADXMintegralErrorDomain
                                                                     code:ADXAdErrorSdkNotInitialize]];
            return;
        }

        MTGNewInterstitialAdManager *adManager = [[MTGNewInterstitialAdManager alloc] initWithPlacementId:placementId
                                                                                                   unitId:unitId
                                                                                                 delegate:strongSelf];
        strongSelf.interstitialAd = adManager;
        if ([adManager isAdReady]) {
            [strongSelf newInterstitialAdResourceLoadSuccess:adManager];
        } else {
            NSString *requestEvent = [NSString stringWithFormat:@"%@. Placement ID - %@, Ad Unit ID - %@",
                                                              ADXAdEventLoad, placementId, unitId];
            ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeInterstitial, requestEvent);
            [adManager loadAd];
        }
    }];
}

- (void)didFailToLoadAd:(NSError *)error {
    self.loading = NO;
    self.adLoaded = NO;
    self.interstitialAd = nil;
    ADXLogEventError(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventLoadFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToLoadAdWithError:)]) {
        [self.delegate didFailToLoadAdWithError:error];
    }
}

- (void)showAdFromRootViewController:(UIViewController *)rootViewController {
    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventShow);
    if (!self.isLoaded || rootViewController == nil) {
        NSError *error = [NSError errorWithDomain:ADXMintegralErrorDomain
                                             code:ADXAdErrorUnknown
                                      description:@"Mintegral interstitial is not ready to show."];
        [self didFailToShowAd:error];
        return;
    }

    self.adLoaded = NO;
    self.presenting = YES;
    [self.interstitialAd showFromViewController:rootViewController];
}

- (void)didFailToShowAd:(NSError *)error {
    ADXLogEventError(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventShowFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToShowAdWithError:)]) {
        [self.delegate didFailToShowAdWithError:error];
    }
}

#pragma mark - MTGNewInterstitialAdDelegate

- (void)newInterstitialAdResourceLoadSuccess:(MTGNewInterstitialAdManager *)adManager {
    if (adManager != self.interstitialAd || !self.loading) {
        return;
    }

    self.loading = NO;
    self.adLoaded = YES;
    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventLoaded);
    if ([self.delegate respondsToSelector:@selector(didLoadAd)]) {
        [self.delegate didLoadAd];
    }
}

- (void)newInterstitialAdLoadFail:(NSError *)error adManager:(MTGNewInterstitialAdManager *)adManager {
    if (adManager == self.interstitialAd && self.loading) {
        [self didFailToLoadAd:error];
    }
}

- (void)newInterstitialAdShowSuccess:(MTGNewInterstitialAdManager *)adManager {
    if (adManager != self.interstitialAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventShown);
    if ([self.delegate respondsToSelector:@selector(willPresentScreen)]) {
        [self.delegate willPresentScreen];
    }
}

- (void)newInterstitialAdShowFail:(NSError *)error adManager:(MTGNewInterstitialAdManager *)adManager {
    if (adManager != self.interstitialAd || !self.presenting) {
        return;
    }

    self.presenting = NO;
    self.interstitialAd = nil;
    [self didFailToShowAd:error];
}

- (void)newInterstitialAdClicked:(MTGNewInterstitialAdManager *)adManager {
    if (adManager != self.interstitialAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventClick);
    if ([self.delegate respondsToSelector:@selector(didClickAd)]) {
        [self.delegate didClickAd];
    }
}

- (void)newInterstitialAdDismissedWithConverted:(BOOL)converted adManager:(MTGNewInterstitialAdManager *)adManager {
    if (adManager != self.interstitialAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeInterstitial, ADXAdEventClose);
    self.presenting = NO;
    self.interstitialAd = nil;
    if ([self.delegate respondsToSelector:@selector(willDismissScreen)]) {
        [self.delegate willDismissScreen];
    }
    if ([self.delegate respondsToSelector:@selector(didDismissScreen)]) {
        [self.delegate didDismissScreen];
    }
}

@end
