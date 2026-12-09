//
//  ADXVungleRewardedAd.m
//  ADXLibrary-LiftOff
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import "ADXVungleRewardedAd.h"
#import "ADXVungleAdapter.h"

#import <ADXLibrary/ADXAdLogEvent.h>
#import <VungleAdsSDK/VungleAdsSDK.h>

@interface ADXVungleRewardedAd () <VungleRewardedDelegate>
@property (strong) VungleRewarded *rewardedAd;
@property (assign) BOOL loading;
@property (assign) BOOL adLoaded;
@property (assign) BOOL presenting;
@property (assign) BOOL rewardGranted;
@end

@implementation ADXVungleRewardedAd

@synthesize delegate;
@synthesize adNetworkInfo;

- (BOOL)isLoaded {
    return self.adLoaded && [self.rewardedAd canPlayAd];
}

- (void)loadAdWithMediationData:(ADXMediationData *)mediation {
    ADXDebugLog(@"loadAdWithMediationData");
    if (self.loading || self.presenting) {
        return;
    }

    [self prepareToLoadNewAd];
    NSDictionary *configuration = mediation.customEventParams;
    NSString *placementId = configuration[@"placement_id"];
    if (![placementId isKindOfClass:NSString.class] || !placementId.length) {
        NSError *error = [NSError errorWithDomain:ADXVungleErrorDomain
                                             code:ADXAdErrorInvalidRequest
                                      description:@"Liftoff requires placement_id."];
        [self didFailToLoadAd:error];
        return;
    }

    self.loading = YES;
    __weak typeof(self) weakSelf = self;
    [ADXVungleAdapter initializeSdkWithConfiguration:configuration
                                    completionHandler:^(BOOL success, NSError * _Nullable error) {
        __strong typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (!success) {
            [strongSelf didFailToLoadAd:error ?: [NSError errorWithDomain:ADXVungleErrorDomain
                                                                     code:ADXAdErrorSdkNotInitialize]];
            return;
        }

        strongSelf.rewardedAd = [[VungleRewarded alloc] initWithPlacementId:placementId];
        strongSelf.rewardedAd.delegate = strongSelf;
        NSString *requestEvent = [NSString stringWithFormat:@"%@. Placement ID - %@",
                                                          ADXAdEventLoad, placementId];
        ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, requestEvent);
        [strongSelf.rewardedAd load:nil];
    }];
}

- (void)showAdFromRootViewController:(UIViewController *)rootViewController {
    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventShow);
    if (!self.isLoaded || rootViewController == nil) {
        NSError *error = [NSError errorWithDomain:ADXVungleErrorDomain
                                             code:ADXAdErrorUnknown
                                      description:@"Liftoff rewarded ad is not ready to show."];
        [self didFailToShowAd:error];
        return;
    }

    self.adLoaded = NO;
    self.presenting = YES;
    [self.rewardedAd presentWith:rootViewController];
}

- (void)prepareToLoadNewAd {
    self.loading = NO;
    self.adLoaded = NO;
    self.presenting = NO;
    self.rewardGranted = NO;
    self.rewardedAd.delegate = nil;
    self.rewardedAd = nil;
}

- (void)didFailToLoadAd:(NSError *)error {
    [self prepareToLoadNewAd];
    ADXLogEventError(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventLoadFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToLoadAdWithError:)]) {
        [self.delegate didFailToLoadAdWithError:error];
    }
}

- (void)didFailToShowAd:(NSError *)error {
    ADXLogEventError(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventShowFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToShowAdWithError:)]) {
        [self.delegate didFailToShowAdWithError:error];
    }
}

#pragma mark - VungleRewardedDelegate

- (void)rewardedAdDidLoad:(VungleRewarded *)rewarded {
    if (rewarded != self.rewardedAd || !self.loading) {
        return;
    }

    self.loading = NO;
    self.adLoaded = YES;
    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventLoaded);
    if ([self.delegate respondsToSelector:@selector(didLoadAd)]) {
        [self.delegate didLoadAd];
    }
}

- (void)rewardedAdDidFailToLoad:(VungleRewarded *)rewarded withError:(NSError *)error {
    if (rewarded == self.rewardedAd && self.loading) {
        [self didFailToLoadAd:error];
    }
}

- (void)rewardedAdDidTrackImpression:(VungleRewarded *)rewarded {
    if (rewarded != self.rewardedAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventShown);
    if ([self.delegate respondsToSelector:@selector(willPresentScreen)]) {
        [self.delegate willPresentScreen];
    }
}

- (void)rewardedAdDidFailToPresent:(VungleRewarded *)rewarded withError:(NSError *)error {
    if (rewarded == self.rewardedAd && self.presenting) {
        [self prepareToLoadNewAd];
        [self didFailToShowAd:error];
    }
}

- (void)rewardedAdDidClick:(VungleRewarded *)rewarded {
    if (rewarded != self.rewardedAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventClick);
    if ([self.delegate respondsToSelector:@selector(didClickAd)]) {
        [self.delegate didClickAd];
    }
}

- (void)rewardedAdDidRewardUser:(VungleRewarded *)rewarded {
    if (rewarded != self.rewardedAd || !self.presenting || self.rewardGranted) {
        return;
    }

    self.rewardGranted = YES;
    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventReward);
    if ([self.delegate respondsToSelector:@selector(didRewardUserWithReward:)]) {
        [self.delegate didRewardUserWithReward:[ADXReward unspecifiedReward]];
    }
}

- (void)rewardedAdWillClose:(VungleRewarded *)rewarded {
    if (rewarded == self.rewardedAd && self.presenting &&
        [self.delegate respondsToSelector:@selector(willDismissScreen)]) {
        [self.delegate willDismissScreen];
    }
}

- (void)rewardedAdDidClose:(VungleRewarded *)rewarded {
    if (rewarded != self.rewardedAd || !self.presenting) {
        return;
    }

    ADXLogEvent(ADXAdNetworkLiftOff, ADXAdTypeRewarded, ADXAdEventClose);
    [self prepareToLoadNewAd];
    if ([self.delegate respondsToSelector:@selector(didDismissScreen)]) {
        [self.delegate didDismissScreen];
    }
}

@end
